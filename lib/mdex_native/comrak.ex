defmodule MDExNative.Comrak do
  @moduledoc deprecated: "Use MDExNative instead."

  @moduledoc ~S"""
  Markdown parsing and rendering powered by the Rust `comrak` crate.

  Elixir bindings for Comrak's parser and renderers.

  Deprecated: use `MDExNative` instead.

  Options follow Rust [`comrak::Options`](https://docs.rs/comrak/latest/comrak/struct.Options.html),
  plus `:sanitize`, `:syntax_highlight`, and `:budget`. `MDExNative.Options` documents
  them. Every function takes a keyword list, a map, or the `%MDExNative.Options{}`
  that `MDExNative.Options.validate/1` returns, which it uses without checking again.

  ## Return values

  `parse_document/2`, `markdown_to_html/2`, `markdown_to_xml/2`, and the
  `document_to_*` functions return `{:ok, result}` or `{:error, exception}`.
  A failed or unavailable syntax highlighter is a `MDExNative.SyntaxHighlightError`.
  Markdown that isn't valid UTF-8, or a document with a node or field the NIF
  can't decode, is a `MDExNative.InvalidInputError`.
  Each has a bang variant, such as `markdown_to_html!/2`, that returns the result
  or raises the exception. Invalid options are a `NimbleOptions.ValidationError`;
  see `MDExNative.Options`.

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
    `MDExNative.Comrak.BlockId`, which HTML renders as `id="^name"` on the block
    it ends.

  ## Grid tables and math blocks

  - `extension: [grid_table: true]` parses Pandoc-style grid tables into
    `MDExNative.Comrak.GridTable` nodes, with cells that hold blocks and span
    columns and rows. `render: [grid_table_widths: true]` adds a `<colgroup>`
    with each column's share of the width, as a percentage by default.
    `render: [grid_table_width_unit: :ch]` writes each column's width in the
    source, in `ch`, instead.
  - `extension: [math_dollars: true, math_dollars_block: true]` parses lines
    between `$$` fences as a `MDExNative.Comrak.MathBlock`.

  ## Link reference definitions

  `parse: [leave_link_reference_definitions: true]` keeps each definition,
  such as `[label]: https://example.com "Title"`, in the AST as a
  `MDExNative.Comrak.LinkReferenceDefinition` instead of consuming it. HTML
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

      iex> MDExNative.Comrak.markdown_to_html("# Hello")
      {:ok, "<h1>Hello</h1>\n"}

      iex> MDExNative.Comrak.markdown_to_html("- [x] done", extension: [tasklist: true])
      {:ok, "<ul>\n<li><input type=\"checkbox\" checked=\"\" disabled=\"\" /> done</li>\n</ul>\n"}

      iex> MDExNative.Comrak.anchorize("Hello World")
      "hello-world"

      iex> MDExNative.Comrak.markdown_to_html("Visible %%hidden%% text", extension: [ofm_comments: true])
      {:ok, "<p>Visible  text</p>\n"}
  """

  alias MDExNative.ComrakConverter

  @typedoc "Markdown source text."
  @type markdown :: String.t()

  @typedoc "Rendered HTML."
  @type html :: String.t()

  @typedoc "Rendered CommonMark XML."
  @type xml :: String.t()

  @typedoc "Parsed fenced code block info string."
  @type code_fence_info :: %{
          language: String.t(),
          metadata: String.t(),
          attributes: %{String.t() => String.t() | true}
        }

  @typedoc "Parsed MDExNative.Comrak AST node."
  @type ast_node :: struct()

  @typedoc "Comrak [`Extension`](https://docs.rs/comrak/latest/comrak/options/struct.Extension.html) options."
  @type extension_options :: keyword() | map()

  @typedoc "Comrak [`Parse`](https://docs.rs/comrak/latest/comrak/options/struct.Parse.html) options."
  @type parse_options :: keyword() | map()

  @typedoc "Comrak [`Render`](https://docs.rs/comrak/latest/comrak/options/struct.Render.html) options."
  @type render_options :: keyword() | map()

  @doc ~S"""
  Parses Markdown into a generic MDExNative.Comrak AST.

  ## Examples

      iex> MDExNative.Comrak.parse_document("# Hello")
      {:ok,
       %MDExNative.Comrak.Document{
         nodes: [
           %MDExNative.Comrak.Heading{
             nodes: [
               %MDExNative.Comrak.Text{literal: "Hello", sourcepos: %MDExNative.Comrak.Sourcepos{start: {1, 3}, end: {1, 7}}}
             ],
             level: 1,
             setext: false,
             sourcepos: %MDExNative.Comrak.Sourcepos{start: {1, 1}, end: {1, 7}}
           }
         ],
         sourcepos: %MDExNative.Comrak.Sourcepos{start: {1, 1}, end: {1, 7}}
       }}
  """
  @doc deprecated: "Use MDExNative.parse_document/2 instead."
  @spec parse_document(markdown(), MDExNative.Options.input()) ::
          {:ok, MDExNative.Comrak.Document.t()} | {:error, Exception.t()}
  def parse_document(markdown, options \\ []) when is_binary(markdown) do
    MDExNative.Render.call(:parse_document, markdown, options) |> comrak_result()
  end

  @doc """
  Same as `parse_document/2` but raises the error instead of returning it.
  """
  @doc deprecated: "Use MDExNative.parse_document!/2 instead."
  @spec parse_document!(markdown(), MDExNative.Options.input()) ::
          MDExNative.Comrak.Document.t()
  def parse_document!(markdown, options \\ []) when is_binary(markdown) do
    markdown |> parse_document(options) |> unwrap!()
  end

  @doc ~S"""
  Converts Markdown to HTML.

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

      iex> MDExNative.Comrak.markdown_to_html("**bold**")
      {:ok, "<p><strong>bold</strong></p>\n"}

      iex> MDExNative.Comrak.markdown_to_html("- [x] done", extension: [tasklist: true])
      {:ok, "<ul>\n<li><input type=\"checkbox\" checked=\"\" disabled=\"\" /> done</li>\n</ul>\n"}

      iex> MDExNative.Comrak.markdown_to_html("<h1>Title</h1><p>Content</p>", render: [unsafe: true], sanitize: [rm_tags: ["h1"]])
      {:ok, "Title<p>Content</p>\n"}

      # default disabled syntax highlighter
      iex> markdown = "```rust\nfn main() {}\n```"
      iex> MDExNative.Comrak.markdown_to_html(markdown)
      {:ok, "<pre><code class=\"language-rust\">fn main() {}\n</code></pre>\n"}

  """
  @doc deprecated: "Use MDExNative.to_html/2 instead."
  @spec markdown_to_html(markdown(), MDExNative.Options.input()) ::
          {:ok, html()} | {:error, Exception.t()}
  def markdown_to_html(markdown, options \\ []) when is_binary(markdown) do
    MDExNative.Render.call(:markdown_to_html_with_options, markdown, options) |> comrak_result()
  end

  @doc """
  Same as `markdown_to_html/2` but raises the error instead of returning it.
  """
  @doc deprecated: "Use MDExNative.to_html!/2 instead."
  @spec markdown_to_html!(markdown(), MDExNative.Options.input()) :: html()
  def markdown_to_html!(markdown, options \\ []) when is_binary(markdown) do
    markdown |> markdown_to_html(options) |> unwrap!()
  end

  @doc ~S"""
  Converts a generic MDExNative.Comrak document to HTML.
  """
  @doc deprecated: "Use MDExNative.to_html/2 instead."
  @spec document_to_html(MDExNative.Comrak.Document.t(), MDExNative.Options.input()) ::
          {:ok, html()} | {:error, Exception.t()}
  def document_to_html(%MDExNative.Comrak.Document{} = document, options \\ []) do
    document
    |> ComrakConverter.from_comrak()
    |> then(&MDExNative.Render.call(:document_to_html_with_options, &1, options))
    |> comrak_result()
  end

  @doc """
  Same as `document_to_html/2` but raises the error instead of returning it.
  """
  @doc deprecated: "Use MDExNative.to_html!/2 instead."
  @spec document_to_html!(MDExNative.Comrak.Document.t(), MDExNative.Options.input()) :: html()
  def document_to_html!(%MDExNative.Comrak.Document{} = document, options \\ []) do
    document |> document_to_html(options) |> unwrap!()
  end

  @doc ~S"""
  Converts Markdown to XML.

  ## Examples

      iex> MDExNative.Comrak.markdown_to_xml("# Hello")
      {:ok, "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE document SYSTEM \"CommonMark.dtd\">\n<document xmlns=\"http://commonmark.org/xml/1.0\">\n  <heading level=\"1\">\n    <text xml:space=\"preserve\">Hello</text>\n  </heading>\n</document>\n"}

      iex> MDExNative.Comrak.markdown_to_xml("# Hello", render: [sourcepos: true])
      {:ok, "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE document SYSTEM \"CommonMark.dtd\">\n<document sourcepos=\"1:1-1:7\" xmlns=\"http://commonmark.org/xml/1.0\">\n  <heading sourcepos=\"1:1-1:7\" level=\"1\">\n    <text sourcepos=\"1:3-1:7\" xml:space=\"preserve\">Hello</text>\n  </heading>\n</document>\n"}
  """
  @doc deprecated: "Use MDExNative.to_xml/2 instead."
  @spec markdown_to_xml(markdown(), MDExNative.Options.input()) ::
          {:ok, xml()} | {:error, Exception.t()}
  def markdown_to_xml(markdown, options \\ []) when is_binary(markdown) do
    MDExNative.Render.call(:markdown_to_xml_with_options, markdown, options) |> comrak_result()
  end

  @doc """
  Same as `markdown_to_xml/2` but raises the error instead of returning it.
  """
  @doc deprecated: "Use MDExNative.to_xml!/2 instead."
  @spec markdown_to_xml!(markdown(), MDExNative.Options.input()) :: xml()
  def markdown_to_xml!(markdown, options \\ []) when is_binary(markdown) do
    markdown |> markdown_to_xml(options) |> unwrap!()
  end

  @doc ~S"""
  Converts a generic MDExNative.Comrak document to XML.
  """
  @doc deprecated: "Use MDExNative.to_xml/2 instead."
  @spec document_to_xml(MDExNative.Comrak.Document.t(), MDExNative.Options.input()) ::
          {:ok, xml()} | {:error, Exception.t()}
  def document_to_xml(%MDExNative.Comrak.Document{} = document, options \\ []) do
    document
    |> ComrakConverter.from_comrak()
    |> then(&MDExNative.Render.call(:document_to_xml_with_options, &1, options))
    |> comrak_result()
  end

  @doc """
  Same as `document_to_xml/2` but raises the error instead of returning it.
  """
  @doc deprecated: "Use MDExNative.to_xml!/2 instead."
  @spec document_to_xml!(MDExNative.Comrak.Document.t(), MDExNative.Options.input()) :: xml()
  def document_to_xml!(%MDExNative.Comrak.Document{} = document, options \\ []) do
    document |> document_to_xml(options) |> unwrap!()
  end

  @doc ~S"""
  Converts a generic MDExNative.Comrak document to CommonMark.
  """
  @doc deprecated: "Use MDExNative.to_markdown/2 instead."
  @spec document_to_commonmark(MDExNative.Comrak.Document.t(), MDExNative.Options.input()) ::
          {:ok, markdown()} | {:error, Exception.t()}
  def document_to_commonmark(%MDExNative.Comrak.Document{} = document, options \\ []) do
    document
    |> ComrakConverter.from_comrak()
    |> then(&MDExNative.Render.call(:document_to_commonmark_with_options, &1, options))
    |> comrak_result()
  end

  @doc """
  Same as `document_to_commonmark/2` but raises the error instead of returning it.
  """
  @doc deprecated: "Use MDExNative.to_markdown!/2 instead."
  @spec document_to_commonmark!(MDExNative.Comrak.Document.t(), MDExNative.Options.input()) ::
          markdown()
  def document_to_commonmark!(%MDExNative.Comrak.Document{} = document, options \\ []) do
    document |> document_to_commonmark(options) |> unwrap!()
  end

  @doc ~S"""
  Converts text to a heading anchor.

  ## Examples

      iex> MDExNative.Comrak.anchorize("Hello World")
      "hello-world"
  """
  @doc deprecated: "Use MDExNative.anchorize/1 instead."
  @spec anchorize(String.t()) :: String.t()
  def anchorize(text) when is_binary(text) do
    MDExNative.anchorize(text)
  end

  @doc ~S"""
  Returns whether a URL is considered dangerous or not.

  Calls [`comrak::html::dangerous_url/1`](https://docs.rs/comrak/latest/comrak/html/fn.dangerous_url.html).

  ## Examples

      iex> MDExNative.Comrak.dangerous_url?("javascript:alert(1)")
      true

      iex> MDExNative.Comrak.dangerous_url?("https://elixir-lang.org")
      false

      iex> MDExNative.Comrak.dangerous_url?("data:image/png;base64,AAAA")
      false

  """
  @doc deprecated: "Use MDExNative.dangerous_url?/1 instead."
  @spec dangerous_url?(String.t()) :: boolean()
  def dangerous_url?(url) when is_binary(url) do
    MDExNative.dangerous_url?(url)
  end

  @doc ~S"""
  Parses a fenced code block info string into generic parts.

  The first word is returned as the language, the remaining text is preserved as
  metadata, and shell-like tokens in the metadata are exposed as attributes.

  ## Examples

      iex> MDExNative.Comrak.parse_code_fence_info(~s(elixir pre_class="demo" highlight_lines=2 include_highlights))
      %{
        language: "elixir",
        metadata: ~s(pre_class="demo" highlight_lines=2 include_highlights),
        attributes: %{
          "pre_class" => "demo",
          "highlight_lines" => "2",
          "include_highlights" => true
        }
      }

      iex> MDExNative.Comrak.parse_code_fence_info("")
      %{language: "", metadata: "", attributes: %{}}

  """
  @doc deprecated: "MDEx 0.16 splits the info string itself."
  @spec parse_code_fence_info(String.t() | nil) :: code_fence_info()
  def parse_code_fence_info(info) when is_binary(info) or is_nil(info) do
    {language, metadata} = split_code_fence_info(info || "")

    %{
      language: language,
      metadata: metadata,
      attributes: code_fence_attributes(metadata)
    }
  end

  @spec split_code_fence_info(String.t()) :: {String.t(), String.t()}
  defp split_code_fence_info(info) do
    case String.split(info, ~r/\s+/, parts: 2, trim: true) do
      [language, metadata] -> {language, metadata}
      [language] -> {language, ""}
      [] -> {"", ""}
    end
  end

  @spec code_fence_attributes(String.t()) :: %{String.t() => String.t() | true}
  defp code_fence_attributes(metadata) do
    metadata
    |> OptionParser.split()
    |> Map.new(fn token ->
      case String.split(token, "=", parts: 2) do
        [key, value] -> {key, value}
        [key] -> {key, true}
      end
    end)
  end

  @doc false
  @spec native_syntax_highlight(keyword() | map()) :: keyword() | map()
  defdelegate native_syntax_highlight(value), to: MDExNative.SyntaxHighlight, as: :native

  @doc false
  @spec legacy_syntax_highlight(map()) :: map()
  defdelegate legacy_syntax_highlight(options), to: MDExNative.SyntaxHighlight, as: :legacy

  @spec comrak_result({:ok, String.t() | MDEx.Parser.document()} | {:error, Exception.t()}) ::
          {:ok, String.t() | MDExNative.Comrak.Document.t()}
          | {:error,
             NimbleOptions.ValidationError.t()
             | MDExNative.InvalidInputError.t()
             | MDExNative.ParseTimeExceededError.t()
             | MDExNative.ParseMemoryExceededError.t()
             | MDExNative.SyntaxHighlightError.t()}
  defp comrak_result({:ok, %{nodes: _nodes} = document}),
    do: {:ok, ComrakConverter.to_comrak(document)}

  defp comrak_result({:ok, value}), do: {:ok, value}
  defp comrak_result({:error, error}), do: {:error, comrak_error(error)}

  @spec comrak_error(Exception.t()) :: Exception.t()
  defp comrak_error(%MDEx.InvalidInputError{reason: :invalid_utf8}),
    do: %MDExNative.InvalidInputError{reason: :invalid_utf8}

  defp comrak_error(%MDEx.DecodeError{}),
    do: %MDExNative.InvalidInputError{reason: :invalid_document}

  defp comrak_error(%MDEx.ParseTimeExceededError{parse_time: time}),
    do: %MDExNative.ParseTimeExceededError{parse_time: time}

  defp comrak_error(%MDEx.ParseMemoryExceededError{parse_memory: memory}),
    do: %MDExNative.ParseMemoryExceededError{parse_memory: memory}

  defp comrak_error(%MDEx.SyntaxHighlightError{message: message}),
    do: %MDExNative.SyntaxHighlightError{message: message}

  defp comrak_error(error), do: error

  @spec unwrap!({:ok, value} | {:error, Exception.t()}) :: value
        when value: String.t() | MDExNative.Comrak.Document.t()
  defp unwrap!({:ok, value}), do: value
  defp unwrap!({:error, error}), do: raise(error)
end
