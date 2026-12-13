# AGENTS.md

Before finishing, run what CI runs:

- `MDEX_NATIVE_BUILD=1 mix test`, which also runs the NIF's `cargo test`
- `python3 -m unittest discover -s .github/scripts`, the dependency and release checks
