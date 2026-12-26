# Tools

`xcodegen generate --spec Examples/project.yml` regenerates the examples project
(XcodeGen: `brew install xcodegen`).

`Tools/released_pins.sh` fails while a dependency is pinned to a revision or
a branch rather than a released version: the `release` job runs it
first when it proposes a release.

`Tools/check_rules.py` checks the rules of AGENTS.md that must hold (every
CI job runs it before the tests): run it before pushing.
