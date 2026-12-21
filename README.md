# MDExNative

Markdown parser in NIF: Comrak, Ammonia, Lumis, and Syntect.

Used by:
- [MDEx](https://github.com/leandrocp/mdex)
- [NimblePublisher](https://github.com/dashbitco/nimble_publisher)

It uses the following Rust crates:

- [`comrak`](https://github.com/kivikakk/comrak) for Markdown parsing and rendering
- [`ammonia`](https://github.com/rust-ammonia/ammonia) for HTML sanitization
- [`lumis`](https://lumis.sh) or [`syntect`](https://crates.io/crates/syntect)/[`two-face`](https://crates.io/crates/two-face) for syntax highlighting

Most applications should use `MDEx` directly to benefit from plugins, Document AST, Phoenix LiveView integration, streaming, additional syntax highlighting features, extra formats, MD sigil, and more.

But this project offers direct access to underlying Rust crates when you don't need all those features, or need a bit more performance, or less dependencies.

## Installation

Add `:mdex_native` to your dependencies:

```elixir
def deps do
  [
    {:mdex_native, "~> 0.1"}
  ]
end
```

mdex_native 0.5.0 and later need MDEx 0.16.0 or later. With MDEx 0.15, keep `{:mdex_native, "0.4.0"}`, or run `mix deps.update mdex` to get MDEx 0.15.3, which keeps it.

## Quickstart

See all [examples](https://github.com/leandrocp/mdex_native/tree/main/examples).

Guides:

- [Sanitization](guides/sanitization.md)
- [Syntax highlighting](guides/syntax_highlighting.md)

## Development

```sh
export MDEX_NATIVE_BUILD=1
mix setup
mix test
```

## Precompiled Artifacts

Precompiled NIFs are downloaded from GitHub network by default,
but you can opt-in to download from CloudFlare:

```elixir
config :mdex_native, artifact_source: :cloudflare
```

Since version v0.2.3 and valid values are `:github` and `:cloudflare`.
Defaults to `:github`.

Artifacts target the NIF ABI rather than individual OTP releases. The NIF 2.15
artifacts support OTP 22 and newer.

## Packages

### [MDExNative](https://mdex-native.hexdocs.pm/MDExNative.html)

Markdown parsing and rendering.

```elixir
html = MDExNative.to_html!("# Hello")
```

Comrak options are accepted as a keyword list, a map or an `%MDExNative.Options{}` struct from `MDExNative.Options.validate/1`, which skips checking them again on each call. See [`comrak::Options`](https://docs.rs/comrak/latest/comrak/struct.Options.html). MDExNative also accepts `:sanitize` and `:syntax_highlight`.

```elixir
html = MDExNative.to_html!("- [x] done", extension: [tasklist: true])
```

It also exposes XML, CommonMark, AST parsing, and heading anchor helpers, and returns the node structs and exceptions of `MDEx`. See the moduledoc.

`MDExNative.safe_html/2` sanitizes HTML with Ammonia, with the options and defaults of `MDEx.safe_html/2`. By default it also escapes the whole string; `escape: [content: false]` keeps the tags:

```elixir
html = ~s|<script>alert("xss")</script><p>Hello <strong>MDEx</strong></p>|

MDExNative.safe_html(html, escape: [content: false])
#=> "<p>Hello <strong>MDEx</strong></p>"
```

`MDExNative.Comrak`, its `MDExNative.Comrak.*` node structs and the `MDExNative.*Error` exceptions are deprecated.
