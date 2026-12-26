#!/usr/bin/env python3
"""Exercise the existing workflow at its GitHub boundary without network access."""
import json
import os
from pathlib import Path
import shlex
import subprocess
import sys
import tempfile
import unittest

import yaml

ROOT = Path(__file__).resolve().parents[1]
WORKFLOW = yaml.safe_load((ROOT / '.github/workflows/project-intake.yml').read_text())
JOB = WORKFLOW['jobs']['sync']
SCRIPT = next(step['run'] for step in JOB['steps'] if step['name'] == 'Reconcile Project item')
DEFAULTS = {'Status': 'Backlog', 'Priority': 'P2', 'Size': 'S',
            'Area': 'Product', 'Initiative': 'Base Bash Demo'}
FIELDS = [{'id': index, 'name': name,
           'options': [{'id': value, 'name': {'raw': value}} for value in (default, 'Custom')]}
          for index, (name, default) in enumerate(DEFAULTS.items(), 1)]


def fake_github(arguments):
    """Fail closed for every GitHub operation outside the fixture's exact set."""
    state_path = Path(os.environ['INTAKE_FIXTURE_STATE'])
    state = json.loads(state_path.read_text())
    state['calls'].append(arguments)
    if arguments[:2] == ['project', 'list']:
        state_path.write_text(json.dumps(state))
        print('API rate limit already exceeded', file=sys.stderr)
        return 1
    if not arguments or arguments[0] != 'api':
        raise AssertionError(f'Unexpected GitHub command: {arguments}')
    if arguments[1] == '--method':
        method, endpoint = arguments[2:4]
    else:
        method, endpoint = 'GET', arguments[1]
    base = 'orgs/basefoundry/projectsV2/16'
    if method == 'GET' and endpoint == 'repos/basefoundry/base-bash-libs-demo/issues/93':
        result = {'id': 42, 'node_id': 'I_fixture', 'state': 'open', 'title': 'Intake fixture',
                  'html_url': 'https://github.com/basefoundry/base-bash-libs-demo/issues/93'}
    elif method == 'GET' and endpoint == 'users/basefoundry':
        result = {'type': 'Organization'}
    elif method == 'GET' and endpoint == 'orgs/basefoundry/projectsV2?per_page=100':
        result = [{'title': 'base-bash-libs-demo', 'number': 16}]
    elif method == 'GET' and endpoint == base + '/fields?per_page=100':
        result = FIELDS
    elif method == 'GET' and endpoint == base + '/items':
        result = [{'id': 101, 'content': {'id': 42}}] if state['exists'] else []
    elif method == 'POST' and endpoint == base + '/items':
        if state['exists']:
            raise AssertionError('Duplicate item creation during replay')
        state['exists'] = True
        result = {'id': 101}
        if state['shape'] == 'nested':
            result = {'value': result}
        elif state['shape'] == 'missing':
            result = {}
        elif state['shape'] == 'invalid':
            result = {'id': 'not-an-item-id'}
    elif method == 'PATCH' and endpoint == base + '/items/101':
        payload = json.load(sys.stdin)
        for field in payload['fields']:
            name = next(row['name'] for row in FIELDS if row['id'] == field['id'])
            if field['value'] not in (DEFAULTS[name], 'Custom'):
                raise AssertionError(f'Unknown option {field}')
            state['current'][name] = field['value']
        result = {}
    elif method == 'GET' and endpoint == base + '/items/101':
        result = {'id': 101, 'fields': [
            {'name': name, 'value': {'name': {'raw': value}}}
            for name, value in state['current'].items()]}
    else:
        raise AssertionError(f'Unexpected GitHub operation: {method} {endpoint}')
    state_path.write_text(json.dumps(state))
    print(json.dumps(result))
    return 0


class IntakeTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix='beacon-intake-fixture-')
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.state_path = self.root / 'state.json'
        self.write_state()
        command = self.root / 'gh'
        command.write_text('#!/usr/bin/env bash\nexec ' + shlex.quote(sys.executable) + ' '
                           + shlex.quote(str(Path(__file__).resolve())) + ' --fixture-gh "$@"\n')
        command.chmod(0o755)
        self.environment = os.environ.copy()
        self.environment.update({key: str(value) for key, value in JOB['env'].items()
                                 if '${{' not in str(value)})
        self.environment.update({'PATH': str(self.root) + os.pathsep + os.environ['PATH'],
                                 'GH_TOKEN': 'fixture-only', 'GITHUB_REPOSITORY': 'basefoundry/base-bash-libs-demo',
                                 'BASE_PROJECT_OWNER': 'basefoundry', 'BASE_PROJECT_TITLE': 'base-bash-libs-demo',
                                 'BASE_PROJECT_ISSUE_NUMBER': '93', 'BASE_PROJECT_PR_NUMBER': '',
                                 'INTAKE_FIXTURE_STATE': str(self.state_path)})

    def write_state(self, shape='root', exists=False, current=None):
        self.state_path.write_text(json.dumps({'shape': shape, 'exists': exists,
                                               'current': current or {}, 'calls': []}))

    def run_workflow(self):
        return subprocess.run(['bash', '-c', SCRIPT], env=self.environment,
                              text=True, capture_output=True, timeout=30)

    def assert_success(self, result):
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn('via REST fallback', result.stdout)
        self.assertEqual(json.loads(self.state_path.read_text())['current'], DEFAULTS)

    def test_root_level_item_id_and_defaults(self):
        self.assert_success(self.run_workflow())

    def test_nested_item_id_compatibility(self):
        self.write_state(shape='nested')
        self.assert_success(self.run_workflow())

    def test_missing_item_id_fails_clearly_then_partial_replay_recovers(self):
        self.write_state(shape='missing')
        result = self.run_workflow()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('REST Project item add did not return a valid item id', result.stderr)
        self.assert_success(self.run_workflow())
        calls = json.loads(self.state_path.read_text())['calls']
        self.assertEqual(sum(call[:3] == ['api', '--method', 'POST'] for call in calls), 1)

    def test_malformed_item_id_is_rejected(self):
        self.write_state(shape='invalid')
        result = self.run_workflow()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('REST Project item add did not return a valid item id', result.stderr)

    def test_existing_values_and_item_are_preserved_on_replay(self):
        current = {name: 'Custom' for name in DEFAULTS}
        current['Status'] = 'Backlog'
        self.write_state(exists=True, current=current)
        result = self.run_workflow()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        state = json.loads(self.state_path.read_text())
        self.assertEqual(state['current'], current)
        self.assertFalse(any(call[:3] in (['api', '--method', 'POST'], ['api', '--method', 'PATCH'])
                             for call in state['calls']))

    def test_initiative_default_matches_repository_configuration(self):
        configuration = yaml.safe_load((ROOT / '.github/base-project.yml').read_text())
        self.assertEqual(JOB['env']['BASE_PROJECT_DEFAULT_INITIATIVE'],
                         configuration['project']['issue_defaults']['initiative'])


if __name__ == '__main__':
    if sys.argv[1:2] == ['--fixture-gh']:
        sys.exit(fake_github(sys.argv[2:]))
    unittest.main()
