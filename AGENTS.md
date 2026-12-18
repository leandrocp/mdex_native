# AGENTS.md

Before finishing, run what CI runs:

- `MDEX_NATIVE_BUILD=1 mix test`, which also runs the NIF's `cargo test`
- `python3 -m unittest discover -s .github/scripts`, the dependency and release checks

Options:

- The options contract is `priv/options.exs` of the `mdex_core` dependency. Change it in `mdex_core`; this package reads it from `Application.app_dir(:mdex_core, "priv/options.exs")`.
- `MDExNative.Options` builds its schema, struct, docs and checks from that file. A new option also needs its field in `native/mdex_native_nif/src/types/options.rs`, in its `Decoder`, its `apply` and `decoded_options/2`; the test of `MDExNative.Native.decoded_options/1` fails until the option is decoded and applied.
- Every function takes a keyword list, a map or `%MDExNative.Options{}`, and never validates a struct again.
- This package depends on no other parser package, in any Mix environment, and names none in code, docs or the changelog.
