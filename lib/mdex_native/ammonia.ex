defmodule MDExNative.Ammonia do
  @moduledoc ~S"""
  HTML sanitization powered by the Rust `ammonia` crate.

  `safe_html/2` is deprecated: use `MDExNative.safe_html/2` instead.

  See the [Sanitization](sanitization.html) guide for Markdown rendering and
  raw HTML behavior.
  """

  @typedoc "See `t:MDExNative.sanitize_option/0`."
  @type sanitize_option :: MDExNative.sanitize_option()

  @typedoc "See `t:MDExNative.sanitize_options/0`."
  @type sanitize_options :: MDExNative.sanitize_options()

  @typedoc "See `t:MDExNative.safe_html_options/0`."
  @type options :: MDExNative.safe_html_options()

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
  @doc deprecated: "Use MDExNative.safe_html/1 instead."
  @spec safe_html(String.t(), options()) :: String.t()
  def safe_html(html, opts \\ []) when is_binary(html) and is_list(opts) do
    MDExNative.safe_html(html, opts)
  end
end
