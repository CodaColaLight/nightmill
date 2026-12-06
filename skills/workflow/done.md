## Definition of done

Spec approved, every acceptance criterion is a test (in `/next` written first by the `tester`
and seen failing before the code), the check is green, the manual check
(`verification.manualCheckText`) is done when a change touches `verification.manualCheckPaths`, the
PR says how it was verified. `verification.benchRule` applies when set. Tests are mandatory.
A manual check is done only when the session itself, in this run, performed every step `verification.manualCheckText`
names and saw the outcome it asks for. It is not done when any step needs a person (to watch, look or click), an
interactive session, a device, account or service the session does not have, or a wait the run does not make, or when
only part of it was performed; there is no "partly done". A test, the check, or reading the changed text is never
reported as the manual check. The session does not ask the maintainer and does not stop: it reports
`Manual check: not done` in the pull request (**CI and merging**) and goes on.

