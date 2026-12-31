# AGENTS.md

Before finishing, run what CI runs:

- `MDEX_NATIVE_BUILD=1 mix test`, which also runs the NIF's `cargo test`
- `python3 -m unittest discover -s .github/scripts`, the dependency and release checks

Options:

- The options contract is `priv/options.exs` of the `mdex_core` dependency. Change it in `mdex_core`; this package reads it from `Application.app_dir(:mdex_core, "priv/options.exs")`.
- `MDExNative.Options` builds its schema, struct, docs and checks from that file. A new option also needs its field in `native/mdex_native_nif/src/types/options.rs`, in its `Decoder`, its `apply` and `decoded_options/2`; the test of `MDExNative.Native.decoded_options/1` fails until the option is decoded and applied.
- Every function takes a keyword list, a map or `%MDExNative.Options{}`, and never validates a struct again.
- This package depends on no other parser package, in any Mix environment, and names none in code, docs or the changelog.

Code:

- A deprecated function says so only through `@deprecated "Use X instead."` on the function, so every caller gets a compile warning. Never write a deprecation note for a function in a `@moduledoc`, a `@doc`, a `@typedoc` or the README. Only a whole deprecated module keeps `@moduledoc deprecated:`, because Elixir has no `@deprecated` for modules.
- Call functions directly, in a pipe when it reads better, as in `markdown |> MDExNative.parse_document(options) |> comrak_result()`. Never dispatch on an atom that names the function, as in `apply(parser, :to_html, args)` or `call(:parse_document, input, options)`.
- Each test checks one behaviour, and its name says that behaviour. Never put several scenarios in one test.

Releases:

- A release pull request, such as the one `leandrocp/github-actions/elixir-release` opens, ends its description with `Diff: [vPREV...SHA](https://github.com/OWNER/REPO/compare/vPREV...SHA)`, a compare link from the previous release tag to the head commit of the release pull request. The release action writes that line on every run; never remove it.
