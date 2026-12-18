defmodule MDExNative.Ammonia do
  @moduledoc ~S"""
  HTML sanitization powered by the Rust `ammonia` crate.

  `safe_html/2` is deprecated: use `MDExNative.safe_html(html, escape: [content: false])` instead.

  See the [Sanitization](sanitization.html) guide for Markdown rendering and
  raw HTML behavior.
  """

  @typedoc "See `t:MDExNative.sanitize_option/0`."
  @type sanitize_option :: MDExNative.sanitize_option()

  @typedoc "See `t:MDExNative.sanitize_options/0`."
  @type sanitize_options :: MDExNative.sanitize_options()

  @typedoc "Options for `safe_html/2`."
  @type options :: [
          sanitize: sanitize_option(),
          escape_content: boolean(),
          escape_curly_braces_in_code: boolean()
        ]

  @doc """
  Sanitizes an HTML string.

  ## Options

  - `:sanitize` - `t:sanitize_option/0`. Defaults to `:clean`.
  - `:escape_content` - `boolean/0`. Defaults to `false`.
    Escapes the full sanitized HTML string when enabled.
  - `:escape_curly_braces_in_code` - `boolean/0`. Defaults to `true`.
    Escapes `{` and `}` inside `<code>` tags.

  ## Examples

  Set allowed tags, replacing the default tag list:

      iex> MDExNative.Ammonia.safe_html("<h1>Title</h1><p>Content</p>", sanitize: [tags: ["p"]])
      "Title<p>Content</p>"

  Add an allowed tag without replacing the defaults:

      iex> MDExNative.Ammonia.safe_html("<custom>Intro</custom>", sanitize: [add_tags: ["custom"]])
      "<custom>Intro</custom>"

  Remove an allowed tag from the defaults:

      iex> MDExNative.Ammonia.safe_html("<h1>Title</h1><p>Content</p>", sanitize: [rm_tags: ["h1"]])
      "Title<p>Content</p>"

  Combine operations:

      iex> MDExNative.Ammonia.safe_html(~s|<h1>Title</h1><section data-kind="note" onclick="x">Content</section>|, sanitize: [add_tags: ["section"], add_tag_attributes: %{"section" => ["data-kind"]}, rm_tags: ["h1"]])
      ~s|Title<section data-kind="note">Content</section>|

  """
  @doc deprecated: "Use MDExNative.safe_html(html, escape: [content: false]) instead."
  @spec safe_html(String.t(), options()) :: String.t()
  def safe_html(html, opts \\ []) when is_binary(html) and is_list(opts) do
    opts =
      Keyword.validate!(opts,
        sanitize: :clean,
        escape_content: false,
        escape_curly_braces_in_code: true
      )

    MDExNative.Native.safe_html(
      html,
      MDExNative.Sanitize.normalize(opts[:sanitize]),
      opts[:escape_content],
      opts[:escape_curly_braces_in_code]
    )
  end
end
