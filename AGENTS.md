# AGENTS.md

Before finishing, run what CI runs:

- `MDEX_NATIVE_BUILD=1 mix test`, which also runs the NIF's `cargo test`
- `python3 -m unittest discover -s .github/scripts`, the dependency and release checks

Options:

- `priv/options.exs` is a copy of MDEx's options contract. Never edit it here: change it in MDEx, then run `mix mdex_native.options <sha>`. CI runs `mix mdex_native.options --check`.
- `MDExNative.Options` builds its schema, struct, docs and checks from that file. A new option also needs its field in `native/mdex_native_nif/src/types/options.rs`; the `default_options/0` test fails until it has one.
- Every function takes a keyword list, a map or `%MDExNative.Options{}`, and never validates a struct again.
- This package depends on no other parser package, in any Mix environment, and names none in code, docs or the changelog.
