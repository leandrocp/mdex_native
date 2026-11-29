# Syntax highlighting

Syntax highlighting is off by default and turned on with the
`:syntax_highlight` option. Two engines are available:

- `:lumis` - uses [`Lumis`](https://lumis.sh)
- `:syntect` - uses [Syntect](https://crates.io/crates/syntect) with [`two-face`](https://crates.io/crates/two-face)

With it off, fenced code blocks still render as code blocks with their content
unchanged, and the language name goes on the `<pre>` class.

## Lumis

Add a parser to your deps for every language you highlight:

```elixir
{:lumis_wasm_rust, "~> 0.26"},
{:lumis_wasm_elixir, "~> 0.26"}
```

The full list is at [docs.lumis.sh/reference/languages](https://docs.lumis.sh/reference/languages).

Configure MDExNative before compiling dependencies:

```elixir
config :mdex_native, syntax_highlighter: :lumis
```

Then pass `syntax_highlight` when rendering:

````elixir
markdown = """
```rust
fn main() {
    println!("Hello from Lumis");
}
```
"""

html = MDExNative.Comrak.markdown_to_html!(markdown,
  syntax_highlight: [
    engine: :lumis,
    opts: [
      formatter: {:html_inline, theme: "catppuccin_macchiato"}
    ]
  ]
)
````

Lumis formatters and options are documented in [`Lumis`](https://lumis.hexdocs.pm/Lumis.html#t:formatter/0).
MDExNative reads `:formatter`, `:rainbow_brackets`, and `:word_diff` with the
same Rust code as the `:lumis` package, so the `:lumis` package itself is not
needed. Install it only to build a custom `%Lumis.Theme{}`.

Set `word_diff: true` in the engine options to mark changed words in `diff`
fences. This requires the `:lumis_wasm_diff` parser package.

### Inline code

Inline code is highlighted when it names a language, with a `{:lang}` suffix
or, with `extension: [inline_code_attributes: true]`, a `language-*` class:

```markdown
Add `{:mdex, "~> 0.14"}{:elixir}` to your deps, then call `MDEx.to_html!(md)`{.language-elixir}.
```

Unlabeled inline code is left alone. Pass `inline_code: false` to turn it off.

### Highlighting budgets

Pass a budget in the engine options to bound each code block:

```elixir
MDExNative.Comrak.markdown_to_html!(markdown,
  syntax_highlight: [
    engine: :lumis,
    opts: [
      formatter: :html_linked,
      budget: [time_limit: 1_000, match_limit: 4096]
    ]
  ]
)
```

Omitted or `nil` limits use Lumis's defaults: 5000 milliseconds and 8192
in-progress query matches. `time_limit: 0` disables the time limit. The time
budget covers parsing and highlighting each block, excluding language loading;
it is checked cooperatively, so it is not a hard deadline for the Markdown render.

When time runs out, the whole block is rendered as escaped plain text with
`data-lumis-budget="time"` on its `<pre>`. Reaching the match limit keeps the
block highlighted, with some scopes missing, and marks it
`data-lumis-budget="matches"`.

### Parsers are dependencies

A parser is a WebAssembly module published as a
[`lumis_wasm_*`](https://hex.pm/packages?sort=name&search=lumis_wasm_) package.
Nothing is compiled in and nothing is fetched at runtime: name a language you
haven't installed and that fence comes out as plain text.

If a parser's queries fail to compile or the highlighting runtime fails, that
fence also falls back to escaped plain text. Its HTML formatter and options
still apply, and the rest of the document renders normally. Invalid options
and formatter errors still raise.

Loading happens on first use, which costs a Wasmtime compile the first time.
Compiled parsers are cached where `:lumis` keeps its own, `config :lumis,
:data_dir` or `LUMIS_DATA_DIR` or the `:lumis` application's `priv`, so later
runs skip the compile and a project that also uses `:lumis` compiles each
parser once. Without `:lumis`, the cache is in MDExNative's `priv`.

## Syntect

Configure MDExNative before compiling dependencies:

```elixir
config :mdex_native, syntax_highlighter: :syntect
```

Then pass a Syntect theme:

````elixir
markdown = """
```rust
fn main() {
    println!("Hello from Syntect");
}
```
"""

html = MDExNative.Comrak.markdown_to_html!(markdown,
  syntax_highlight: [
    engine: :syntect,
    opts: [theme: "Catppuccin Macchiato"]
  ]
)
````

Syntect theme names come from [`two-face`](https://crates.io/crates/two-face).
An unknown theme name renders code as plain text.

Inline code is highlighted as with Lumis, see [Inline code](#inline-code). The
`<code>` gets the theme's background, or the `syntax-highlighting` class without
a theme.

## Artifact size

Bundle size depends on the selected highlighter:

| Config | Compressed artifact size |
| --- | ---: |
| `syntax_highlighter: :lumis` | 5 MB |
| `syntax_highlighter: :syntect` | 3 MB |
| `syntax_highlighter: nil` | 1 MB |

Parsers are not in those numbers. They arrive as their own Hex packages, so you
only download the languages you asked for.

## Legacy CPUs

Modern CPU features are enabled by default. If your environment has an older
CPU, use legacy artifacts:

```elixir
config :mdex_native, use_legacy_artifacts: true
```

## Single binaries with ampoule

[ampoule](https://github.com/filipecabaco/ampoule) rebuilds the NIF for
`wasm32-wasip1-threads` when it packs your application. That needs an ampoule
version that packs Rustler 0.39 NIFs and reads `[nifs.<app>]` from
`ampoule.toml`, which no ampoule release does yet.

Ampoule can't read `config :mdex_native, syntax_highlighter:`, so name the same
highlighter in your `ampoule.toml`. With Lumis, also name the languages to link
in: each grammar adds to the binary's size and memory, and a language left out
renders as plain text.

```toml
[nifs.mdex_native]
features = ["lumis", "lang-elixir", "lang-rust"]    # or ["syntect"]
```

The `lang-*` features, the `lang-bundle-*` bundles and `all-languages` are the
ones [Lumis](https://docs.rs/lumis) has. Native builds ignore them.
