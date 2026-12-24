# MDExNative

Markdown parser powered by NIFs.

Used by:
- [MDEx](https://github.com/leandrocp/mdex)
- [NimblePublisher](https://github.com/dashbitco/nimble_publisher)

It uses the following Rust crates:

- [`comrak`](https://github.com/kivikakk/comrak) for Markdown parsing and rendering
- [`ammonia`](https://github.com/rust-ammonia/ammonia) for HTML sanitization
- [`lumis`](https://lumis.sh) or [`syntect`](https://crates.io/crates/syntect)/[`two-face`](https://crates.io/crates/two-face) for syntax highlighting

It can also highlight with [`makeup`](https://hex.pm/packages/makeup), an Elixir library.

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

## Quickstart

```elixir
MDExNative.to_html!("# Hello **world**")
#=> "<h1>Hello <strong>world</strong></h1>"

MDExNative.to_html!("- [x] done", extension: [tasklist: true])
#=> "<ul>\n<li><input type=\"checkbox\" checked=\"\" disabled=\"\" /> done</li>\n</ul>"

MDExNative.safe_html(~s|<script>alert("xss")</script><p>Hi</p>|, escape: [content: false])
#=> "<p>Hi</p>"
```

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

## Compile from Source

Install [Rust](https://www.rust-lang.org/tools/install) and a C compiler, and add `:rustler` to your deps:

```elixir
{:rustler, ">= 0.0.0", optional: true}
```

Then force the build in `config/config.exs`:

```elixir
config :rustler_precompiled, :force_build, mdex_native: true
```

Or set `MDEX_NATIVE_BUILD=1` when compiling.
