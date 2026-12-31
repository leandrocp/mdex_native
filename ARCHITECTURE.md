# Architecture

mdex_native is a single [Rustler] NIF, [`native/mdex_native_nif`][nif], loaded by [`MDExNative.Native`][native.ex]. It parses and renders Markdown with [comrak], can highlight code fences with [Lumis], [syntect] or [makeup], and can sanitize the HTML with [ammonia].

```text
Markdown, or an MDEx document term
  -> comrak parses it into an AST (attributes, shortcodes, phoenix_heex, grid_table)
  -> MdexFormatter writes comrak's HTML, plus node attributes on links and images
       when :unsafe is set without :attributes (comrak writes them otherwise)
       code fences -> the build's highlighter adapter, if it has one
                        lumis:   lumis_adapter -> lumis_runtime -> lumis_render
                        syntect: comrak's SyntectAdapter with two-face syntaxes and themes
                      or makeup_adapter, in every build
  -> ammonia, when :sanitize is set
  -> lol_html escapes curly braces inside code, when phoenix_heex is on
  -> HTML
```

`MdexFormatter` is in [`html_formatter.rs`][html_formatter], the render entry points and the ammonia and [lol_html] steps in [`lib.rs`][lib.rs]. See the [sanitization] and [syntax highlighting] guides for the options.

## Build variants

`config :mdex_native, syntax_highlighter: :lumis | :syntect | nil` is read at compile time in [`native.ex`][native.ex]. It turns on the matching Cargo feature in [`Cargo.toml`][cargo] and picks the [rustler_precompiled] artifact: `--lumis`, `--syntect` or plain, each with a `legacy_cpu` build. A NIF has at most one of these two highlighters. Asking for the other one at render time returns `:lumis_not_enabled` or `:syntect_not_enabled`.

`MDEX_NATIVE_BUILD=1` or `config :rustler_precompiled, :force_build, mdex_native: true` compiles the NIF from source instead of downloading it.

## Lumis

The `lumis` feature compiles [`lumis-core`][lumis-core] and [`lumis-wasm-runtime`][lumis-wasm-runtime] into the NIF. Parsers are not compiled in. They are WASM modules shipped in `lumis_wasm_*` dependencies.

[`MDExNative.Application`][application.ex] collects `priv/parsers` from every `lumis_wasm_*` application on the code path and hands them to the NIF, with the directory for compiled parsers. That is the directory the `:lumis` application would use, `config :lumis, :data_dir`, then `LUMIS_DATA_DIR`, then its `priv/lumis`, resolved through OTP without loading Lumis code; without `:lumis` it is this application's `priv/lumis`. It does this at boot and again before the first render that highlights, because templates can be rendered during `mix compile`, when no application is running.

The NIF decodes the `:formatter` option with [`lumis_core::elixir`][lumis-core-elixir], the decoder `lumis_nif` uses, so options are read as callers write them and get the same defaults and errors. Nothing in the `:lumis` application is called, and it does not have to be installed.

A fence goes through [`lumis_adapter.rs`][lumis_adapter], which implements comrak's [`SyntaxHighlighterAdapter`][adapter-trait], then [`lumis_runtime.rs`][lumis_runtime], which turns the source into highlight events, then [`lumis_render.rs`][lumis_render], which applies MDEx's info-string decorators and writes the HTML with a lumis-core formatter. Highlighting runs on the runtime's own threads with 8 MiB stacks, since nested injections recurse once per layer and overflow a dirty scheduler's stack.

### Two runtimes when `:lumis` is installed

An application that also highlights with `:lumis` runs two Lumis runtimes, one in `lumis_nif` and one here.

They share files: the parser packages and the compiled-module cache under the Lumis data directory. Reusing a compiled parser requires the same Wasmtime version, parser bytes, target, and compatible engine settings. Different Wasmtime patch versions use separate cache entries.

The [cache-alignment workflow](.github/workflows/wasmtime-cache.yml) compares our lockfile with the standalone NIF lockfile at an immutable Lumis release commit. It runs on dependency changes and gates publishing. To target a new Lumis release, update `LUMIS_REF` in that workflow and align our lockfile with it, without tightening public dependency requirements. The check guarantees version alignment for that pair, not cache hits for arbitrary package combinations; users can still mix versions and use separate compilation caches.

They don't share memory. Each NIF has its own [wasmtime] engine and Tree-sitter [`WasmStore`][wasmstore], so a language used by both is loaded twice, and each store has its own `store_full` limit. With lumis 0.10.0 and mdex_native 0.2.10 on macOS arm64, the first language costs about 15 MB and 120 ms per NIF, and each additional language about 2.7 MB and 13 ms.

This is on purpose. comrak calls the adapter synchronously inside the NIF call, and a NIF can't call back into Elixir halfway through, so the highlighter has to live in this library. Sharing one runtime would need either a native contract between the two NIFs ([`enif_dynamic_resource_call`][dyncall] or a C API) or fence highlighting moved out of the render and into Elixir. At these numbers, neither pays for itself.

### WASI

A build for `target_os = "wasi"` (`wasm32-wasip1-threads`) is how [ampoule] packs an application that uses mdex_native into a single binary. Ampoule builds the crate with `cargo rustc --target wasm32-wasip1-threads --crate-type staticlib`, with the features the application sets in its `ampoule.toml`. It doesn't see `config :mdex_native, syntax_highlighter:`, so an application that highlights repeats it there:

```toml
[nifs.mdex_native]
features = ["lumis", "lang-elixir"]
```

Wasmtime can't run inside WebAssembly, so the `lumis` feature of a WASI build has no parser packages and no store; [`Cargo.toml`][cargo] swaps its dependencies for that target. The grammars are the ones the [`lumis`][lumis-crate] crate links statically for the `lang-*` features the application names. [`lumis_runtime_wasi.rs`][lumis_runtime_wasi] replaces `lumis_runtime.rs` with the same interface, so the adapter and `lumis_render.rs` are shared. It highlights on one thread with an 8 MiB stack, and `configure_lumis_store` does nothing.

The Rust workflow builds and tests the crate for `wasm32-wasip1-threads` under Wasmtime, with Rustler patched the way ampoule patches it.

## syntect

The `syntect` feature uses comrak's [`SyntectAdapter`][syntect-adapter] with the syntax definitions and themes from [two-face], all compiled into the NIF. There is no runtime setup, no parser package and no data directory. The set of supported languages is fixed when the NIF is built.

## makeup

makeup is an Elixir library, and the NIF can't call Elixir while it renders. [`MDExNative.Render`][render.ex] makes two NIF calls instead. `code_spans/2` parses the source and returns the `{language, code}` pair of each fence and of each inline code that names a language. [`MDExNative.Makeup`][makeup.ex] highlights each distinct pair. The render NIF receives the HTML in a map keyed by the same pair, and [`makeup_adapter.rs`][makeup_adapter] writes it. A pair without an entry renders as it does without a highlighter.

The source is parsed twice, and `budget:` applies to each parse. The adapter is behind no Cargo feature.

[Rustler]: https://github.com/rusterlium/rustler
[rustler_precompiled]: https://github.com/philss/rustler_precompiled
[comrak]: https://github.com/kivikakk/comrak
[adapter-trait]: https://docs.rs/comrak/latest/comrak/adapters/trait.SyntaxHighlighterAdapter.html
[syntect-adapter]: https://docs.rs/comrak/latest/comrak/plugins/syntect/struct.SyntectAdapter.html
[ammonia]: https://github.com/rust-ammonia/ammonia
[lol_html]: https://github.com/cloudflare/lol-html
[Lumis]: https://lumis.sh
[makeup]: https://hex.pm/packages/makeup
[lumis-core]: https://docs.rs/lumis-core
[lumis-wasm-runtime]: https://docs.rs/lumis-wasm-runtime
[lumis-core-elixir]: https://github.com/leandrocp/lumis/blob/main/crates/lumis-core/src/elixir.rs
[wasmtime]: https://wasmtime.dev
[wasmstore]: https://docs.rs/tree-sitter/latest/tree_sitter/struct.WasmStore.html
[dyncall]: https://www.erlang.org/doc/apps/erts/erl_nif.html#enif_dynamic_resource_call
[syntect]: https://github.com/trishume/syntect
[two-face]: https://github.com/CosmicHorrorDev/two-face
[nif]: native/mdex_native_nif
[cargo]: native/mdex_native_nif/Cargo.toml
[lib.rs]: native/mdex_native_nif/src/lib.rs
[html_formatter]: native/mdex_native_nif/src/html_formatter.rs
[lumis_adapter]: native/mdex_native_nif/src/lumis_adapter.rs
[makeup_adapter]: native/mdex_native_nif/src/makeup_adapter.rs
[lumis_runtime]: native/mdex_native_nif/src/lumis_runtime.rs
[lumis_render]: native/mdex_native_nif/src/lumis_render.rs
[lumis_runtime_wasi]: native/mdex_native_nif/src/lumis_runtime_wasi.rs
[ampoule]: https://github.com/filipecabaco/ampoule
[lumis-crate]: https://docs.rs/lumis
[render.ex]: lib/mdex_native/render.ex
[makeup.ex]: lib/mdex_native/makeup.ex
[native.ex]: lib/mdex_native/native.ex
[application.ex]: lib/mdex_native/application.ex
[sanitization]: guides/sanitization.md
[syntax highlighting]: guides/syntax_highlighting.md
