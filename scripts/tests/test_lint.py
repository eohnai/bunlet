"""Prove that each lint rule fails on the mistake it is for, and passes the code that replaces it."""

import json
from pathlib import Path
import shutil
import sys
import tempfile
import unittest

SCRIPTS = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(SCRIPTS))
sys.dont_write_bytecode = True
import lint

# The first listener is the code that crashed Bunlet at midnight, fixed in pull request 95.
BAD = {
    'listener_names_its_thread': [
        '''dayChanges = NotificationCenter.default.publisher(for: .NSCalendarDayChanged)
            .sink { _ in continuation.yield(.expire) }''',
        '''Text("a").onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            refresh()
        }''',
        'center.addObserver(forName: name, object: nil, queue: nil) { _ in refresh() }',
        '''center.publisher(for: Notification.Name("day"))
            // Refresh once a day.
            .sink { _ in refresh() }''',
        'center.addObserver(self, selector: #selector(refresh), name: name, object: nil)',
        '''Publishers.Merge(center.publisher(for: first), center.publisher(for: second))
            .sink { _ in refresh() }''',
    ],
    'observation_loop': ['withObservationTracking { store.value } onChange: { refresh() }'],
    'swift_testing': ['import XCTest'],
    'stable_list_identity': ['ForEach(items.indices, id: \\.self) { Text(items[$0]) }',
                             'ForEach(Array(items.enumerated()), id: \\.offset) { Text($0.element) }'],
    # Both setters are past code that the compiler could not build.
    'binding_setter_closure': ['let a = Binding(get: { library.selectedID }, set: library.select)',
                               '''let a = Binding(get: { focus.enabled },  // The saved choice
                                          set: focus.setEnabled)'''],
    'packaged_resources': ['let url = Bundle.module.resourceURL', 'Image("rabbit", bundle: .module)'],
    'force_unwrapping': ['let value = optional!'],
    'force_try': ['let value = try! read()'],
    'force_cast': ['let value = item as! String'],
    'private_swiftui_state': ['struct Card: View { @State var open = false; var body: some View { Text("a") } }'],
    'superfluous_disable_command': ['// swiftlint:disable:next force_try\nlet value = 1'],
    'blanket_disable_command': ['// swiftlint:disable force_try\nlet value = try! read()'],
}
GOOD = [
    '''dayChanges = NotificationCenter.default.publisher(for: .NSCalendarDayChanged)
        .receive(on: DispatchQueue.main).sink { _ in continuation.yield(.expire) }''',
    '''Text("a").onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)
        .receive(on: DispatchQueue.main)) { _ in
        refresh()
    }''',
    '''Publishers.Merge(center.publisher(for: first), center.publisher(for: second))
        .receive(on: DispatchQueue.main)
        .sink { _ in refresh() }''',
    'center.addObserver(forName: name, object: nil, queue: .main) { _ in refresh() }',
    '// withObservationTracking and import XCTest are only mentioned here',
    'let text = "import XCTest"',
    'import Testing',
    'let a = Binding(get: { focus.enabled }, set: { focus.setEnabled($0) })',
    'let a = Binding(get: { focus.enabled }, set: { focus.setEnabled($0) }); change(set: value)',
    'let url = AppResourceDirectory.locate("A.bundle", in: .main, otherwise: Bundle.module.resourceURL)',
    'ForEach(items) { Text($0.name) }',
    'ForEach(Array(items.enumerated()), id: \\.element.id) { Text($0.element.name) }',
    'struct Card: View { @State private var open = false; var body: some View { Text("a") } }',
    'guard let value = optional else { return }',
]


class LintTests(unittest.TestCase):
    def found(self, files: dict[str, str]) -> dict[str, set[str]]:
        with tempfile.TemporaryDirectory() as name:
            folder = Path(name).resolve()
            shutil.copy(lint.ROOT / '.swiftlint.yml', folder)
            (folder / 'Tests').mkdir()
            shutil.copy(lint.ROOT / 'Tests/.swiftlint.yml', folder / 'Tests')
            (folder / 'Sources').mkdir()
            for path, text in files.items():
                (folder / path).write_text(text + '\n')
            result = lint.run(folder, '--reporter', 'json')
            try:
                violations = json.loads(result.stdout)
            except ValueError:
                self.fail(result.stdout + result.stderr)
            self.assertEqual(bool(result.returncode), bool(violations), result.stderr)
            rules = {path: set() for path in files}
            for item in violations:
                rules[str(Path(item['file']).resolve().relative_to(folder))].add(item['rule_id'])
            return rules

    def test_each_rule_fails_on_its_mistake(self):
        files = {f'Sources/{rule}{index}.swift': text for rule, texts in BAD.items() for index, text in enumerate(texts)}
        found = self.found(files)
        for path in files:
            rule = Path(path).stem.rstrip('0123456789')
            with self.subTest(path):
                self.assertIn(rule, found[path])

    def test_every_configured_rule_has_a_bad_example(self):
        text = (lint.ROOT / '.swiftlint.yml').read_text()
        selected = {line.strip()[2:] for line in text.splitlines() if line.startswith('  - ')} - {'custom_rules'}
        custom = {line.strip()[:-1] for line in text.split('custom_rules:\n')[-1].splitlines()
                  if line.startswith('  ') and line[2] != ' ' and line.endswith(':')}
        self.assertEqual(selected | custom, set(BAD))

    def test_correct_code_passes(self):
        files = {f'Sources/Good{index}.swift': text for index, text in enumerate(GOOD)}
        self.assertEqual(self.found(files), {path: set() for path in files})

    def test_tests_may_unwrap_and_observe_once_but_keep_the_other_rules(self):
        self.assertEqual(self.found({'Tests/A.swift': 'let a = optional!', 'Tests/B.swift': 'import XCTest',
                                     'Tests/C.swift': BAD['observation_loop'][0]}),
                         {'Tests/A.swift': set(), 'Tests/B.swift': {'swift_testing'}, 'Tests/C.swift': set()})


if __name__ == '__main__':
    unittest.main()
