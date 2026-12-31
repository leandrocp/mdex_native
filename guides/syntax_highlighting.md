# Syntax highlighting

Syntax highlighting is off by default and turned on with the
`:syntax_highlight` option. Three engines are available:

- `:lumis` - uses [`Lumis`](https://lumis.sh)
- `:syntect` - uses [Syntect](https://crates.io/crates/syntect) with [`two-face`](https://crates.io/crates/two-face)
- `:makeup` - uses [Makeup](https://hex.pm/packages/makeup), whose lexers are written in Elixir

With it off, fenced code blocks still render as code blocks with their content
unchanged, and the language name goes on the `<pre>` class.

## Lumis

Add the bundle of common Lumis parsers to your deps in `mix.exs`:

```elixir
{:lumis_wasm_bundle_common, "~> 0.1"}
```

And enable Lumis in `config/config.exs` before compiling dependencies:

```elixir
config :mdex_native, syntax_highlighter: :lumis
```

The bundle has 20 common languages. To add others, or to install only specific languages, use packages
from the [languages list](https://docs.lumis.sh/reference/languages), such as `{:lumis_wasm_ruby, "~> 0.26"}`.

Then pass `syntax_highlight` when rendering:

````elixir
markdown = """
```rust
fn main() {
    println!("Hello from Lumis");
}
```
"""

html = MDExNative.to_html!(markdown,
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
fences. This requires the `:lumis_wasm_diff` parser package, which the bundle includes.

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
MDExNative.to_html!(markdown,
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
Parsers in the bundle that no document uses are never loaded.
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

html = MDExNative.to_html!(markdown,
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

## Makeup

Add makeup and a lexer to your deps for every language you highlight:

```elixir
{:makeup, "~> 1.2"},
{:makeup_elixir, "~> 1.0"}
```

[makeup_syntect](https://hex.pm/packages/makeup_syntect) adds over 200 languages in one package, such as Bash,
Python, Rust, TOML and YAML:

```elixir
{:makeup_syntect, "~> 0.2"}
```

It needs no MDEx option. It is a precompiled NIF of the Rust library syntect. It leaves Elixir, Erlang and
HTML with EEx to `makeup_elixir`, `makeup_erlang` and `makeup_eex`. When another language has its own lexer package
too, such as `makeup_json`, the lexer that registers last highlights it. To always use the dedicated one, exclude
the language:

```elixir
config :makeup_syntect, excluded_languages: ["elixir", "erlang", "html_eex", "json"]
```

A two-line block takes 2 to 4 ms, against less than 0.2 ms for Elixir with `makeup_elixir`.

It needs no `config :mdex_native, syntax_highlighter:`, and works with every artifact.
Then pass `syntax_highlight` when rendering:

````elixir
markdown = """
```elixir
IO.puts("Hello from Makeup")
```
"""

html = MDExNative.to_html!(markdown, syntax_highlight: [engine: :makeup])
````

Makeup writes CSS classes and no colors. `Makeup.stylesheet/2` returns the CSS of one of its styles.
Write it to a file your page loads:

```elixir
File.write!("priv/static/assets/makeup.css", Makeup.stylesheet(:tango_style))
```

or put it in the page:

```elixir
"<style>#{Makeup.stylesheet(:tango_style)}</style>" <> html
```

`:opts` takes the two options of `Makeup.highlight/2`, and their defaults are makeup's:

- `formatter_options: [css_class: "highlight", highlight_tag: "span"]` sets the class of `<pre>`, or of
  `<code>` for inline code, and the tag around each token. With `css_class: "makeup"`, the CSS is
  `Makeup.stylesheet(:tango_style, "makeup")`.
- `lexer_options: []` goes to the lexer of every block. Makeup marks matching brackets with `data-group-id`
  and a random prefix, so two renders of the same code differ. `lexer_options: [group_prefix: "group"]`
  makes them equal.

Three things to know about its output:

- 28 of makeup's 32 styles set no text color, so a token that the style does not color takes the text color
  of the page. For a dark style on a light page, add a rule such as `.highlight {color: #abb2bf}`.
- There are no inline styles, so the HTML has no colors in email or RSS. Use Lumis with
  `formatter: {:html_inline, theme: "onedark"}` there.
- `sanitize:` with its default rules keeps the classes and removes `data-group-id`. To keep it, pass
  `sanitize: [add_tag_attributes: %{"span" => ["data-group-id"]}]`.

A language without a lexer, and code whose lexer raises, render as they do without `syntax_highlight`.
Inline code is highlighted as with Lumis, see [Inline code](#inline-code). The lexers run in the process
that renders, with no time limit, before the NIF writes the HTML.

## Artifact size

Bundle size depends on the selected highlighter:

| Config | Compressed artifact size |
| --- | ---: |
| `syntax_highlighter: :lumis` | 5 MB |
| `syntax_highlighter: :syntect` | 3 MB |
| `syntax_highlighter: nil` | 1 MB |

Parsers are not in those numbers. They arrive as their own Hex packages, so you
only download the bundle or the languages you add to your deps.

## Legacy CPUs

Modern CPU features are enabled by default. If your environment has an older
CPU, use legacy artifacts:

```elixir
config :mdex_native, use_legacy_artifacts: true
```

## Single binaries with ampoule

[ampoule](https://github.com/filipecabaco/ampoule) rebuilds the NIF for
`wasm32-wasip1-threads` when it packs your application. That needs ampoule
0.1.17 or later.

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
