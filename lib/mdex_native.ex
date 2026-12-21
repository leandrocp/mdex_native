defmodule MDExNative do
  @external_resource "README.md"
  @moduledoc File.read!("README.md") <>
               ~S"""

               ## Return values

               `parse_document/2`, `to_html/2`, `to_xml/2` and `to_markdown/2` return
               `{:ok, result}` or `{:error, exception}`.
               A failed or unavailable syntax highlighter is a `MDEx.SyntaxHighlightError`.
               Markdown that isn't valid UTF-8 is a `MDEx.InvalidInputError`, and a document
               with a node or field that the NIF can't decode is a `MDEx.DecodeError`.
               Each has a bang variant, such as `to_html!/2`, that returns the result
               or raises the exception. Invalid options are a `NimbleOptions.ValidationError`;
               see `MDEx.Options`.

               The `:tagfilter` extension is deprecated but retains its existing behavior
               for compatibility. Use `:sanitize` to clean rendered HTML instead.

               ## Obsidian Flavored Markdown

               These extensions are disabled by default:

               - `extension: [ofm_comments: true]` parses `%%inline comments%%` and multiline
                 comments starting with `%%` at the beginning of a line. Comments remain in
                 the AST, CommonMark, and XML, but are omitted from HTML.
               - `extension: [ofm_callouts: true]` parses callouts such as
                 `> [!warning|metadata]- **Title**`. Callouts support arbitrary types,
                 metadata, Markdown titles, and fold markers (`+` expanded, `-` collapsed).
                 They take precedence over `:alerts` when both are enabled; syntax rejected
                 by callouts can still be parsed as an alert. HTML exposes fold state as
                 data attributes, not interactive folding behavior.
               - Either `:wikilinks_title_after_pipe` or `:wikilinks_title_before_pipe`
                 enables wiki links and `![[url]]` embeds. Embeds set `WikiLink.embed` to
                 `true`, preserve `!` in CommonMark, and render as ordinary links in HTML.
                 Set `extension: [wikilinks_title_after_pipe: true, wikilinks_ignore_embeds: true]`
                 to leave `![[url]]` as literal text while still parsing `[[url]]`.
               - `extension: [ofm_block_ids: true]` parses a trailing `^name` as a
                 `MDEx.BlockId`, which HTML renders as `id="^name"` on the block
                 it ends.

               ## Grid tables and math blocks

               - `extension: [grid_table: true]` parses Pandoc-style grid tables into
                 `MDEx.GridTable` nodes, with cells that hold blocks and span
                 columns and rows. `render: [grid_table_widths: true]` adds a `<colgroup>`
                 with each column's share of the width, as a percentage by default.
                 `render: [grid_table_width_unit: :ch]` writes each column's width in the
                 source, in `ch`, instead.
               - `extension: [math_dollars: true, math_dollars_block: true]` parses lines
                 between `$$` fences as a `MDEx.MathBlock`.

               ## Link reference definitions

               `parse: [leave_link_reference_definitions: true]` keeps each definition,
               such as `[label]: https://example.com "Title"`, in the AST as a
               `MDEx.LinkReferenceDefinition` instead of consuming it. HTML
               renders nothing for it, and CommonMark and XML write it out. Links are still
               resolved while parsing, so CommonMark writes each link inline next to the
               definition.

               ## Attributes

               `extension: [header_attributes: true, fenced_code_attributes: true, inline_code_attributes: true, link_attributes: true]`
               parses `{#id .class key=value}` after a heading, a fenced code block's info
               string, a code span, a link, or an image into the node's `:attrs`.

               HTML includes attributes only with `render: [unsafe: true]`, as they can
               run script like raw HTML can:

               - with `render: [unsafe: true, attributes: true]`, on headings, code blocks
                 (on the `<pre>`), code spans, links, and images.
               - with `render: [unsafe: true]` alone, on links, images, and code spans
                 highlighted by the syntax highlighter's inline code support.

               Attributes Comrak writes itself, such as a link's `href` or `data-sourcepos`,
               take precedence over ones with the same name. Keys set on a document that are
               not valid attribute names are dropped. Sanitize the output of untrusted input.

               ## Examples

                   iex> MDExNative.to_html("# Hello")
                   {:ok, "<h1>Hello</h1>"}

                   iex> MDExNative.to_html("- [x] done", extension: [tasklist: true])
                   {:ok, "<ul>\n<li><input type=\"checkbox\" checked=\"\" disabled=\"\" /> done</li>\n</ul>"}

                   iex> MDExNative.anchorize("Hello World")
                   "hello-world"

                   iex> MDExNative.to_html("Visible %%hidden%% text", extension: [ofm_comments: true])
                   {:ok, "<p>Visible  text</p>"}
               """

  import MDEx.Fragment, only: [is_fragment: 1]

  @behaviour MDEx.Parser

  @compile {:no_warn_undefined, Lumis}

  @typedoc "Options as a `MDEx.Options` struct, a keyword list or a map."
  @type options :: MDEx.Options.input()

  @typedoc "Markdown source text."
  @type markdown :: String.t()

  @typedoc "Rendered HTML."
  @type html :: String.t()

  @typedoc "Rendered CommonMark XML."
  @type xml :: String.t()

  @typedoc """
  Deprecated: use `t:MDEx.Options.sanitize_input/0`. The `sanitize:` mode of
  `MDExNative.Ammonia.safe_html/2`.

  - `nil` - disables sanitization.
  - `:clean` - uses [`ammonia::clean/1`](https://docs.rs/ammonia/latest/ammonia/fn.clean.html).
  - `t:sanitize_options/0` - keyword options for Ammonia's builder,
    for example `[rm_tags: ["h1"]]`.
  """
  @type sanitize_option :: nil | :clean | sanitize_options()

  @typedoc """
  Deprecated: use `t:MDEx.Options.sanitize_options/0`. Keyword options for Ammonia's builder,
  as `MDExNative.Ammonia.safe_html/2` takes them.

  Keys map to Ammonia builder operations. For keys with `set`, `add`, and `rm`
  variants, the base key replaces the default set, `add_*` appends to it, and
  `rm_*` removes from it.
  """
  @type sanitize_options :: [
          tags: [String.t()],
          add_tags: [String.t()],
          rm_tags: [String.t()],
          clean_content_tags: [String.t()],
          add_clean_content_tags: [String.t()],
          rm_clean_content_tags: [String.t()],
          tag_attributes: %{String.t() => [String.t()]},
          add_tag_attributes: %{String.t() => [String.t()]},
          rm_tag_attributes: %{String.t() => [String.t()]},
          tag_attribute_values: %{String.t() => %{String.t() => [String.t()]}},
          add_tag_attribute_values: %{String.t() => %{String.t() => [String.t()]}},
          rm_tag_attribute_values: %{String.t() => %{String.t() => [String.t()]}},
          set_tag_attribute_values: %{String.t() => %{String.t() => String.t()}},
          set_tag_attribute_value: %{String.t() => %{String.t() => String.t()}},
          rm_set_tag_attribute_value: %{String.t() => String.t()},
          generic_attribute_prefixes: [String.t()],
          add_generic_attribute_prefixes: [String.t()],
          rm_generic_attribute_prefixes: [String.t()],
          generic_attributes: [String.t()],
          add_generic_attributes: [String.t()],
          rm_generic_attributes: [String.t()],
          url_schemes: [String.t()],
          add_url_schemes: [String.t()],
          rm_url_schemes: [String.t()],
          url_relative:
            :deny
            | :passthrough
            | {:rewrite_with_base, String.t()}
            | {:rewrite_with_root, {String.t(), String.t()}},
          link_rel: String.t() | nil,
          allowed_classes: %{String.t() => [String.t()]},
          add_allowed_classes: %{String.t() => [String.t()]},
          rm_allowed_classes: %{String.t() => [String.t()]},
          strip_comments: boolean(),
          id_prefix: String.t() | nil,
          filter_style_properties: [String.t()]
        ]

  @typedoc "Options for `safe_html/2`."
  @type safe_html_options :: [
          sanitize: MDEx.Options.sanitize_input(),
          escape: [content: boolean(), curly_braces_in_code: boolean()]
        ]

  @typedoc "Comrak [`Extension`](https://docs.rs/comrak/latest/comrak/options/struct.Extension.html) options."
  @type extension_options :: keyword() | map()

  @typedoc "Comrak [`Parse`](https://docs.rs/comrak/latest/comrak/options/struct.Parse.html) options."
  @type parse_options :: keyword() | map()

  @typedoc "Comrak [`Render`](https://docs.rs/comrak/latest/comrak/options/struct.Render.html) options."
  @type render_options :: keyword() | map()

  @impl true
  @doc """
  Validates the options and returns the `%MDEx.Options{}` struct. See `MDEx.Options`.
  """
  @spec validate_options(MDEx.Parser.options_input()) ::
          {:ok, MDEx.Options.t()} | {:error, NimbleOptions.ValidationError.t()}
  defdelegate validate_options(options), to: MDEx.Options, as: :validate

  @impl true
  @doc """
  Same as `validate_options/1` but returns the struct or raises the `NimbleOptions.ValidationError`.
  """
  @spec validate_options!(MDEx.Parser.options_input()) :: MDEx.Options.t()
  def validate_options!(options), do: options |> validate_options() |> unwrap!()

  @impl true
  @doc """
  Sanitizes an HTML string with the Rust `ammonia` crate.

  See the [Sanitization](sanitization.html) guide for Markdown rendering and
  raw HTML behavior.

  ## Options

  The options and defaults are those of `MDEx.safe_html/2`.

  - `:sanitize` - a keyword list or a map of the sanitize options of `MDEx.Options`, merged over
    `MDEx.Options.default_sanitize_options/0`, `:clean` for ammonia's own allowlists, `nil` for the
    defaults, or `false`, which turns the sanitizer off. Defaults to `nil`.
  - `:escape` - a keyword list of booleans, where `nil` means `true`. `escape: nil` gives the defaults:
    - `:content` - escapes the full sanitized HTML string. Defaults to `true`.
    - `:curly_braces_in_code` - escapes `{` and `}` inside `<code>` tags. Defaults to `true`.

  An unknown option, at the top level or inside `:escape`, or options that are not a keyword list,
  raise `NimbleOptions.ValidationError`, the same as `MDEx.safe_html/2`.

  ## Examples

  Sanitize and escape the full string, the defaults:

      iex> MDExNative.safe_html(~s|<p onclick="x">a & b</p><script>x</script>|)
      "&lt;p&gt;a &amp;amp; b&lt;&#x2f;p&gt;"

  Set allowed tags, replacing the default tag list:

      iex> MDExNative.safe_html("<h1>Title</h1><p>Content</p>", sanitize: [tags: ["p"]], escape: [content: false])
      "Title<p>Content</p>"

  Add an allowed tag without replacing the defaults:

      iex> MDExNative.safe_html("<custom>Intro</custom>", sanitize: [add_tags: ["custom"]], escape: [content: false])
      "<custom>Intro</custom>"

  Remove an allowed tag from the defaults:

      iex> MDExNative.safe_html("<h1>Title</h1><p>Content</p>", sanitize: [rm_tags: ["h1"]], escape: [content: false])
      "Title<p>Content</p>"

  Combine operations:

      iex> MDExNative.safe_html(~s|<h1>Title</h1><section data-kind="note" onclick="x">Content</section>|, sanitize: [add_tags: ["section"], add_tag_attributes: %{"section" => ["data-kind"]}, rm_tags: ["h1"]], escape: [content: false])
      ~s|Title<section data-kind="note">Content</section>|

  """
  @spec safe_html(html(), safe_html_options() | MDEx.Parser.safe_html_options()) :: html()
  def safe_html(html, options \\ []) when is_binary(html) do
    options = validate_safe_html_keys!(options, sanitize: nil, escape: [])

    escape =
      if(options[:escape] == nil, do: [], else: options[:escape])
      |> validate_safe_html_keys!(content: true, curly_braces_in_code: true)
      |> Enum.map(fn {key, value} -> {key, if(value == nil, do: true, else: value)} end)

    MDExNative.Native.safe_html(
      html,
      MDExNative.Sanitize.normalize(safe_html_sanitize(options[:sanitize])),
      escape[:content],
      escape[:curly_braces_in_code]
    )
  end

  @spec safe_html_sanitize(MDEx.Options.sanitize_input()) ::
          MDEx.Options.sanitize_options() | :clean | nil
  defp safe_html_sanitize(nil), do: safe_html_sanitize(MDEx.Options.default_sanitize_options())

  defp safe_html_sanitize(sanitize) do
    case MDEx.Options.validate_sanitize(sanitize) do
      {:ok, false} -> nil
      {:ok, sanitize} -> sanitize
      {:error, error} -> raise error
    end
  end

  @spec validate_safe_html_keys!(MDEx.InvalidInputError.input(), keyword()) :: keyword()
  defp validate_safe_html_keys!(options, defaults) do
    unless Keyword.keyword?(options) do
      raise NimbleOptions.ValidationError,
        value: options,
        message: "expected options to be a keyword list, got: #{inspect(options)}"
    end

    case Keyword.validate(options, defaults) do
      {:ok, options} ->
        options

      {:error, [key | _keys]} ->
        raise NimbleOptions.ValidationError, key: key, message: "unknown option #{inspect(key)}"
    end
  end

  @doc ~S"""
  Parses Markdown into a document: a map with the `MDEx` nodes in `:nodes` and a `:sourcepos`.

  ## Examples

      iex> MDExNative.parse_document("# Hello")
      {:ok,
       %{
         nodes: [
           %MDEx.Heading{
             nodes: [
               %MDEx.Text{literal: "Hello", sourcepos: %MDEx.Sourcepos{start: {1, 3}, end: {1, 7}}}
             ],
             level: 1,
             setext: false,
             sourcepos: %MDEx.Sourcepos{start: {1, 1}, end: {1, 7}}
           }
         ],
         sourcepos: %MDEx.Sourcepos{start: {1, 1}, end: {1, 7}}
       }}
  """
  @impl true
  @spec parse_document(markdown(), MDExNative.options()) ::
          {:ok, MDEx.Parser.document()}
          | {:error, NimbleOptions.ValidationError.t() | MDEx.Parser.markdown_error()}
  def parse_document(markdown, options \\ [])

  def parse_document(markdown, options) when is_binary(markdown) do
    with {:ok, options} <- MDEx.Options.validate(options) do
      MDExNative.Render.parse_document(markdown, options)
    end
  rescue
    error in ArgumentError -> syntax_highlight_error(error, __STACKTRACE__)
  end

  def parse_document(source, options), do: invalid_type(source, options)

  @impl true
  @doc """
  Same as `parse_document/2` but raises the error instead of returning it.
  """
  @spec parse_document!(markdown(), MDExNative.options()) ::
          MDEx.Parser.document()
  def parse_document!(markdown, options \\ []) do
    markdown |> parse_document(options) |> unwrap!()
  end

  @doc ~S"""
  Converts Markdown, a document, such as one `parse_document/2` returns, a node or a non-empty list of nodes to HTML.
  A node or a list of nodes renders as a document that holds them.

  ## Options

  Pass Comrak options as keyword lists matching [`comrak::Options`](https://docs.rs/comrak/latest/comrak/struct.Options.html)
  or the extra `:syntax_highlight` and `:sanitize` options:
  MDExNative adds two top-level options:

  - `:extension` - maps to Comrak's [`Extension` options](https://docs.rs/comrak/latest/comrak/options/struct.Extension.html).
  - `:parse` - maps to Comrak's [`Parse` options](https://docs.rs/comrak/latest/comrak/options/struct.Parse.html).
  - `:render` - maps to Comrak's [`Render` options](https://docs.rs/comrak/latest/comrak/options/struct.Render.html),
  - `:syntax_highlight` - highlights fenced code blocks. Disabled by default.

    Defaults to `syntax_highlight: nil`.

    To highlight code, compile MDExNative with a highlighter and choose the engine:

      **Lumis**

      ```
      config :mdex_native, syntax_highlighter: :lumis

      [engine: :lumis, opts: [formatter: {:html_inline, theme: "catppuccin_macchiato"}]]
      ```

      **Syntect**

      ```
      config :mdex_native, syntax_highlighter: :syntect

      [engine: :syntect, opts: [theme: "Catppuccin Macchiato"]]
      ```

    See the [Syntax highlighting](syntax_highlighting.md) guide for complete examples.

  - `:sanitize` - cleans rendered HTML. Defaults to `nil`.

    See the [Sanitization](sanitization.md) guide for more info.

  - `:budget` - bounds parsing, as `[parse_time: milliseconds, parse_memory: bytes]`.
    `:parse_memory` caps the heap the parse holds. `0` or `nil` means no limit.

  ## Examples

      iex> MDExNative.to_html("**bold**")
      {:ok, "<p><strong>bold</strong></p>"}

      iex> MDExNative.to_html("- [x] done", extension: [tasklist: true])
      {:ok, "<ul>\n<li><input type=\"checkbox\" checked=\"\" disabled=\"\" /> done</li>\n</ul>"}

      iex> MDExNative.to_html("<h1>Title</h1><p>Content</p>", render: [unsafe: true], sanitize: [rm_tags: ["h1"]])
      {:ok, "Title<p>Content</p>"}

      # default disabled syntax highlighter
      iex> markdown = "```rust\nfn main() {}\n```"
      iex> MDExNative.to_html(markdown)
      {:ok, "<pre><code class=\"language-rust\">fn main() {}\n</code></pre>"}

      iex> {:ok, document} = MDExNative.parse_document("# Hello")
      iex> MDExNative.to_html(document)
      {:ok, "<h1>Hello</h1>"}

  """
  @impl true
  @spec to_html(
          markdown() | MDEx.Parser.document() | MDEx.Fragment.t(),
          MDExNative.options()
        ) ::
          {:ok, html()}
          | {:error,
             NimbleOptions.ValidationError.t()
             | MDEx.Parser.markdown_error()
             | MDEx.Parser.document_error()}
  def to_html(source, options \\ [])

  def to_html(markdown, options) when is_binary(markdown) do
    with {:ok, options} <- MDEx.Options.validate(options) do
      markdown |> MDExNative.Render.markdown_to_html(options) |> trim_line_ending()
    end
  rescue
    error in ArgumentError -> syntax_highlight_error(error, __STACKTRACE__)
  end

  def to_html(source, options) do
    case document_source(source) do
      {:ok, document} ->
        with {:ok, options} <- MDEx.Options.validate(options) do
          document |> MDExNative.Render.document_to_html(options) |> trim_line_ending()
        end

      :error ->
        invalid_type(source, options)
    end
  rescue
    error in ArgumentError -> syntax_highlight_error(error, __STACKTRACE__)
  end

  @impl true
  @doc """
  Same as `to_html/2` but raises the error instead of returning it.
  """
  @spec to_html!(
          markdown() | MDEx.Parser.document() | MDEx.Fragment.t(),
          MDExNative.options()
        ) :: html()
  def to_html!(source, options \\ []) do
    source |> to_html(options) |> unwrap!()
  end

  @doc ~S"""
  Converts Markdown, a document, such as one `parse_document/2` returns, a node or a non-empty list of nodes to XML.
  A node or a list of nodes renders as a document that holds them.

  ## Examples

      iex> MDExNative.to_xml("# Hello")
      {:ok, "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE document SYSTEM \"CommonMark.dtd\">\n<document xmlns=\"http://commonmark.org/xml/1.0\">\n  <heading level=\"1\">\n    <text xml:space=\"preserve\">Hello</text>\n  </heading>\n</document>"}

      iex> MDExNative.to_xml("# Hello", render: [sourcepos: true])
      {:ok, "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE document SYSTEM \"CommonMark.dtd\">\n<document sourcepos=\"1:1-1:7\" xmlns=\"http://commonmark.org/xml/1.0\">\n  <heading sourcepos=\"1:1-1:7\" level=\"1\">\n    <text sourcepos=\"1:3-1:7\" xml:space=\"preserve\">Hello</text>\n  </heading>\n</document>"}
  """
  @impl true
  @spec to_xml(markdown() | MDEx.Parser.document() | MDEx.Fragment.t(), MDExNative.options()) ::
          {:ok, xml()}
          | {:error,
             NimbleOptions.ValidationError.t()
             | MDEx.Parser.markdown_error()
             | MDEx.Parser.document_error()}
  def to_xml(source, options \\ [])

  def to_xml(markdown, options) when is_binary(markdown) do
    with {:ok, options} <- MDEx.Options.validate(options) do
      markdown |> MDExNative.Render.markdown_to_xml(options) |> trim_line_ending()
    end
  rescue
    error in ArgumentError -> syntax_highlight_error(error, __STACKTRACE__)
  end

  def to_xml(source, options) do
    case document_source(source) do
      {:ok, document} ->
        with {:ok, options} <- MDEx.Options.validate(options) do
          document |> MDExNative.Render.document_to_xml(options) |> trim_line_ending()
        end

      :error ->
        invalid_type(source, options)
    end
  rescue
    error in ArgumentError -> syntax_highlight_error(error, __STACKTRACE__)
  end

  @impl true
  @doc """
  Same as `to_xml/2` but raises the error instead of returning it.
  """
  @spec to_xml!(
          markdown() | MDEx.Parser.document() | MDEx.Fragment.t(),
          MDExNative.options()
        ) :: xml()
  def to_xml!(source, options \\ []) do
    source |> to_xml(options) |> unwrap!()
  end

  @doc ~S"""
  Converts a document, such as one `parse_document/2` returns, a node or a non-empty list of nodes to CommonMark.
  A node or a list of nodes renders as a document that holds them.
  """
  @impl true
  @spec to_markdown(MDEx.Parser.document() | MDEx.Fragment.t(), MDExNative.options()) ::
          {:ok, markdown()}
          | {:error, NimbleOptions.ValidationError.t() | MDEx.Parser.document_error()}
  def to_markdown(document, options \\ [])

  def to_markdown(source, options) do
    case document_source(source) do
      {:ok, document} ->
        with {:ok, options} <- MDEx.Options.validate(options) do
          document |> MDExNative.Render.document_to_commonmark(options) |> trim_line_ending()
        end

      :error ->
        invalid_type(source, options)
    end
  rescue
    error in ArgumentError -> syntax_highlight_error(error, __STACKTRACE__)
  end

  @impl true
  @doc """
  Same as `to_markdown/2` but raises the error instead of returning it.
  """
  @spec to_markdown!(MDEx.Parser.document() | MDEx.Fragment.t(), MDExNative.options()) ::
          markdown()
  def to_markdown!(document, options \\ []) do
    document |> to_markdown(options) |> unwrap!()
  end

  @doc ~S"""
  Converts text to a heading anchor.

  Returns an anchor for every binary, including one that is not valid UTF-8.

  ## Examples

      iex> MDExNative.anchorize("Hello World")
      "hello-world"
  """
  @impl true
  @spec anchorize(String.t()) :: String.t()
  def anchorize(text) when is_binary(text) do
    MDExNative.Native.text_to_anchor(text)
  end

  @doc ~S"""
  Returns whether a URL is considered dangerous or not.

  Calls [`comrak::html::dangerous_url/1`](https://docs.rs/comrak/latest/comrak/html/fn.dangerous_url.html).
  Returns a boolean for every binary, including one that is not valid UTF-8.

  ## Examples

      iex> MDExNative.dangerous_url?("javascript:alert(1)")
      true

      iex> MDExNative.dangerous_url?("https://elixir-lang.org")
      false

      iex> MDExNative.dangerous_url?("data:image/png;base64,AAAA")
      false

  """
  @impl true
  @spec dangerous_url?(String.t()) :: boolean()
  def dangerous_url?(url) when is_binary(url) do
    MDExNative.Native.dangerous_url(url)
  end

  @spec unwrap!({:ok, value} | {:error, Exception.t()}) :: value
        when value: String.t() | MDEx.Parser.document() | MDEx.Options.t()
  defp unwrap!({:ok, value}), do: value
  defp unwrap!({:error, error}), do: raise(error)

  @spec syntax_highlight_error(ArgumentError.t(), Exception.stacktrace()) ::
          {:error, NimbleOptions.ValidationError.t()} | no_return()
  defp syntax_highlight_error(
         %ArgumentError{message: "invalid value for :syntax_highlight option: " <> _ = message},
         _stacktrace
       ) do
    {:error, %NimbleOptions.ValidationError{key: :syntax_highlight, message: message}}
  end

  defp syntax_highlight_error(error, stacktrace), do: reraise(error, stacktrace)

  @spec document_source(
          MDEx.Parser.document()
          | MDEx.Fragment.t()
          | MDEx.InvalidInputError.input()
        ) :: {:ok, MDEx.Parser.document()} | :error
  defp document_source(source) do
    cond do
      is_fragment(source) ->
        {:ok, %{nodes: List.wrap(source), sourcepos: %MDEx.Sourcepos{}}}

      is_struct(source, MDEx.Document) ->
        {:ok, source}

      is_struct(source) ->
        :error

      is_map(source) ->
        {:ok, source}

      true ->
        :error
    end
  end

  @spec invalid_type(MDEx.InvalidInputError.input(), MDExNative.options()) ::
          {:error, NimbleOptions.ValidationError.t() | MDEx.InvalidInputError.t()}
  defp invalid_type(source, options) do
    with {:ok, _options} <- MDEx.Options.validate(options) do
      {:error, MDEx.InvalidInputError.exception(reason: :invalid_type, found: source)}
    end
  end

  @spec trim_line_ending({:ok, String.t()} | {:error, error}) ::
          {:ok, String.t()} | {:error, error}
        when error: Exception.t()
  defp trim_line_ending({:ok, result}) do
    size = byte_size(result) - 2

    case result do
      <<_::binary-size(^size), ">\n">> -> {:ok, binary_part(result, 0, size + 1)}
      _ -> {:ok, :string.trim(result, :trailing, [~c"\r\n" | ~c"\n\r"])}
    end
  end

  defp trim_line_ending(error), do: error
end
