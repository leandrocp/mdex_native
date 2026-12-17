defmodule MDExNative do
  @external_resource "README.md"
  @moduledoc File.read!("README.md") <>
               ~S"""

               ## Return values

               `parse_document/2`, `markdown_to_html/2`, `markdown_to_xml/2`, and the
               `document_to_*` functions return `{:ok, result}` or `{:error, exception}`.
               A failed or unavailable syntax highlighter is a `MDEx.SyntaxHighlightError`.
               Markdown that isn't valid UTF-8 is a `MDEx.InvalidInputError`, and a document
               with a node or field that the NIF can't decode is a `MDEx.DecodeError`.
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

                   iex> MDExNative.markdown_to_html("# Hello")
                   {:ok, "<h1>Hello</h1>\n"}

                   iex> MDExNative.markdown_to_html("- [x] done", extension: [tasklist: true])
                   {:ok, "<ul>\n<li><input type=\"checkbox\" checked=\"\" disabled=\"\" /> done</li>\n</ul>\n"}

                   iex> MDExNative.anchorize("Hello World")
                   "hello-world"

                   iex> MDExNative.markdown_to_html("Visible %%hidden%% text", extension: [ofm_comments: true])
                   {:ok, "<p>Visible  text</p>\n"}
               """

  @behaviour MDEx.Parser

  @compile {:no_warn_undefined, Lumis}

  @typedoc "Options as a `MDExNative.Options` struct, a keyword list or a map."
  @type options :: MDExNative.Options.t() | [MDExNative.Options.option()] | map()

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

  @typedoc """
  HTML sanitizer mode.

  - `nil` - disables sanitization.
  - `:clean` - uses [`ammonia::clean/1`](https://docs.rs/ammonia/latest/ammonia/fn.clean.html).
  - `t:sanitize_options/0` - keyword options for Ammonia's builder,
    for example `[rm_tags: ["h1"]]`.
  """
  @type sanitize_option :: nil | :clean | sanitize_options()

  @typedoc """
  Keyword options for Ammonia's builder.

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
          sanitize: sanitize_option(),
          escape_content: boolean(),
          escape_curly_braces_in_code: boolean()
        ]

  @typedoc "Comrak [`Extension`](https://docs.rs/comrak/latest/comrak/options/struct.Extension.html) options."
  @type extension_options :: keyword() | map()

  @typedoc "Comrak [`Parse`](https://docs.rs/comrak/latest/comrak/options/struct.Parse.html) options."
  @type parse_options :: keyword() | map()

  @typedoc "Comrak [`Render`](https://docs.rs/comrak/latest/comrak/options/struct.Render.html) options."
  @type render_options :: keyword() | map()

  @impl true
  @doc """
  Validates the options and returns the `%MDExNative.Options{}` struct. See `MDExNative.Options`.
  """
  @spec validate_options(MDEx.Parser.options_input()) ::
          {:ok, MDExNative.Options.t()} | {:error, NimbleOptions.ValidationError.t()}
  defdelegate validate_options(options), to: MDExNative.Options, as: :validate

  @doc """
  Same as `validate_options/1` but returns the struct or raises the `NimbleOptions.ValidationError`.
  """
  @spec validate_options!(MDEx.Parser.options_input()) :: MDExNative.Options.t()
  def validate_options!(options), do: options |> validate_options() |> unwrap!()

  @impl true
  @doc """
  Sanitizes an HTML string with the Rust `ammonia` crate.

  See the [Sanitization](sanitization.html) guide for Markdown rendering and
  raw HTML behavior.

  ## Options

  - `:sanitize` - `t:sanitize_option/0`. Defaults to `:clean`.
  - `:escape_content` - `boolean/0`. Defaults to `false`.
    Escapes the full sanitized HTML string when enabled.
  - `:escape_curly_braces_in_code` - `boolean/0`. Defaults to `true`.
    Escapes `{` and `}` inside `<code>` tags.

  ## Examples

  Set allowed tags, replacing the default tag list:

      iex> MDExNative.safe_html("<h1>Title</h1><p>Content</p>", sanitize: [tags: ["p"]])
      "Title<p>Content</p>"

  Add an allowed tag without replacing the defaults:

      iex> MDExNative.safe_html("<custom>Intro</custom>", sanitize: [add_tags: ["custom"]])
      "<custom>Intro</custom>"

  Remove an allowed tag from the defaults:

      iex> MDExNative.safe_html("<h1>Title</h1><p>Content</p>", sanitize: [rm_tags: ["h1"]])
      "Title<p>Content</p>"

  Combine operations:

      iex> MDExNative.safe_html(~s|<h1>Title</h1><section data-kind="note" onclick="x">Content</section>|, sanitize: [add_tags: ["section"], add_tag_attributes: %{"section" => ["data-kind"]}, rm_tags: ["h1"]])
      ~s|Title<section data-kind="note">Content</section>|

  """
  @spec safe_html(html(), safe_html_options() | MDEx.Parser.safe_html_options()) :: html()
  def safe_html(html, options \\ []) when is_binary(html) and is_list(options) do
    options =
      Keyword.validate!(options,
        sanitize: :clean,
        escape_content: false,
        escape_curly_braces_in_code: true
      )

    MDExNative.Native.safe_html(
      html,
      MDExNative.Sanitize.normalize(options[:sanitize]),
      options[:escape_content],
      options[:escape_curly_braces_in_code]
    )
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
  def parse_document(markdown, options \\ []) when is_binary(markdown) do
    with {:ok, options} <- native_options(options) do
      markdown
      |> MDExNative.Native.parse_document(options)
      |> native_result(markdown)
    end
  end

  @doc """
  Same as `parse_document/2` but raises the error instead of returning it.
  """
  @spec parse_document!(markdown(), MDExNative.options()) ::
          MDEx.Parser.document()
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

      iex> MDExNative.markdown_to_html("**bold**")
      {:ok, "<p><strong>bold</strong></p>\n"}

      iex> MDExNative.markdown_to_html("- [x] done", extension: [tasklist: true])
      {:ok, "<ul>\n<li><input type=\"checkbox\" checked=\"\" disabled=\"\" /> done</li>\n</ul>\n"}

      iex> MDExNative.markdown_to_html("<h1>Title</h1><p>Content</p>", render: [unsafe: true], sanitize: [rm_tags: ["h1"]])
      {:ok, "Title<p>Content</p>\n"}

      # default disabled syntax highlighter
      iex> markdown = "```rust\nfn main() {}\n```"
      iex> MDExNative.markdown_to_html(markdown)
      {:ok, "<pre><code class=\"language-rust\">fn main() {}\n</code></pre>\n"}

  """
  @impl true
  @spec markdown_to_html(markdown(), MDExNative.options()) ::
          {:ok, html()}
          | {:error, NimbleOptions.ValidationError.t() | MDEx.Parser.markdown_error()}
  def markdown_to_html(markdown, options \\ []) when is_binary(markdown) do
    with {:ok, options} <- native_options(options) do
      markdown
      |> MDExNative.Native.markdown_to_html_with_options(options)
      |> native_result(markdown)
    end
  end

  @doc """
  Same as `markdown_to_html/2` but raises the error instead of returning it.
  """
  @spec markdown_to_html!(markdown(), MDExNative.options()) :: html()
  def markdown_to_html!(markdown, options \\ []) when is_binary(markdown) do
    markdown |> markdown_to_html(options) |> unwrap!()
  end

  @doc ~S"""
  Converts a document, such as one `parse_document/2` returns, to HTML.
  """
  @impl true
  @spec document_to_html(MDEx.Parser.document(), MDExNative.options()) ::
          {:ok, html()}
          | {:error, NimbleOptions.ValidationError.t() | MDEx.Parser.document_error()}
  def document_to_html(document, options \\ []) when is_map(document) do
    with {:ok, options} <- native_options(options) do
      document
      |> MDExNative.Native.document_to_html_with_options(options)
      |> native_result(document)
    end
  end

  @doc """
  Same as `document_to_html/2` but raises the error instead of returning it.
  """
  @spec document_to_html!(MDEx.Parser.document(), MDExNative.options()) :: html()
  def document_to_html!(document, options \\ []) when is_map(document) do
    document |> document_to_html(options) |> unwrap!()
  end

  @doc ~S"""
  Converts Markdown to XML.

  ## Examples

      iex> MDExNative.markdown_to_xml("# Hello")
      {:ok, "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE document SYSTEM \"CommonMark.dtd\">\n<document xmlns=\"http://commonmark.org/xml/1.0\">\n  <heading level=\"1\">\n    <text xml:space=\"preserve\">Hello</text>\n  </heading>\n</document>\n"}

      iex> MDExNative.markdown_to_xml("# Hello", render: [sourcepos: true])
      {:ok, "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE document SYSTEM \"CommonMark.dtd\">\n<document sourcepos=\"1:1-1:7\" xmlns=\"http://commonmark.org/xml/1.0\">\n  <heading sourcepos=\"1:1-1:7\" level=\"1\">\n    <text sourcepos=\"1:3-1:7\" xml:space=\"preserve\">Hello</text>\n  </heading>\n</document>\n"}
  """
  @impl true
  @spec markdown_to_xml(markdown(), MDExNative.options()) ::
          {:ok, xml()}
          | {:error, NimbleOptions.ValidationError.t() | MDEx.Parser.markdown_error()}
  def markdown_to_xml(markdown, options \\ []) when is_binary(markdown) do
    with {:ok, options} <- native_options(options) do
      markdown
      |> MDExNative.Native.markdown_to_xml_with_options(options)
      |> native_result(markdown)
    end
  end

  @doc """
  Same as `markdown_to_xml/2` but raises the error instead of returning it.
  """
  @spec markdown_to_xml!(markdown(), MDExNative.options()) :: xml()
  def markdown_to_xml!(markdown, options \\ []) when is_binary(markdown) do
    markdown |> markdown_to_xml(options) |> unwrap!()
  end

  @doc ~S"""
  Converts a document, such as one `parse_document/2` returns, to XML.
  """
  @impl true
  @spec document_to_xml(MDEx.Parser.document(), MDExNative.options()) ::
          {:ok, xml()}
          | {:error, NimbleOptions.ValidationError.t() | MDEx.Parser.document_error()}
  def document_to_xml(document, options \\ []) when is_map(document) do
    with {:ok, options} <- native_options(options) do
      document
      |> MDExNative.Native.document_to_xml_with_options(options)
      |> native_result(document)
    end
  end

  @doc """
  Same as `document_to_xml/2` but raises the error instead of returning it.
  """
  @spec document_to_xml!(MDEx.Parser.document(), MDExNative.options()) :: xml()
  def document_to_xml!(document, options \\ []) when is_map(document) do
    document |> document_to_xml(options) |> unwrap!()
  end

  @doc ~S"""
  Converts a document, such as one `parse_document/2` returns, to CommonMark.
  """
  @impl true
  @spec document_to_commonmark(MDEx.Parser.document(), MDExNative.options()) ::
          {:ok, markdown()}
          | {:error, NimbleOptions.ValidationError.t() | MDEx.Parser.document_error()}
  def document_to_commonmark(document, options \\ []) when is_map(document) do
    with {:ok, options} <- native_options(options) do
      document
      |> MDExNative.Native.document_to_commonmark_with_options(options)
      |> native_result(document)
    end
  end

  @doc """
  Same as `document_to_commonmark/2` but raises the error instead of returning it.
  """
  @spec document_to_commonmark!(MDEx.Parser.document(), MDExNative.options()) ::
          markdown()
  def document_to_commonmark!(document, options \\ []) when is_map(document) do
    document |> document_to_commonmark(options) |> unwrap!()
  end

  @doc ~S"""
  Converts text to a heading anchor.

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

  @doc ~S"""
  Parses a fenced code block info string into generic parts.

  The first word is returned as the language, the remaining text is preserved as
  metadata, and shell-like tokens in the metadata are exposed as attributes.

  ## Examples

      iex> MDExNative.parse_code_fence_info(~s(elixir pre_class="demo" highlight_lines=2 include_highlights))
      %{
        language: "elixir",
        metadata: ~s(pre_class="demo" highlight_lines=2 include_highlights),
        attributes: %{
          "pre_class" => "demo",
          "highlight_lines" => "2",
          "include_highlights" => true
        }
      }

      iex> MDExNative.parse_code_fence_info("")
      %{language: "", metadata: "", attributes: %{}}

  """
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

  @spec native_options(MDExNative.options()) ::
          {:ok, MDExNative.Options.t()} | {:error, NimbleOptions.ValidationError.t()}
  defp native_options(options) do
    MDExNative.Application.configure_lumis_store()
    MDExNative.Options.native(options)
  end

  @spec native_result(
          {:error,
           {:lumis_error, String.t()}
           | {:parse_time_exceeded, pos_integer()}
           | {:parse_memory_exceeded, pos_integer()}
           | :invalid_utf8
           | :invalid_document}
          | :lumis_not_enabled
          | :syntect_not_enabled
          | String.t()
          | MDEx.Parser.document(),
          String.t() | MDEx.Parser.document()
        ) ::
          {:ok, String.t() | MDEx.Parser.document()}
          | {:error, MDEx.Parser.markdown_error() | MDEx.Parser.document_error()}
  defp native_result({:error, {:lumis_error, reason}}, _input) do
    highlight_error("""
    Lumis failed to highlight a code block.

    #{reason}

    """)
  end

  defp native_result({:error, {:parse_time_exceeded, parse_time}}, _input),
    do: {:error, %MDEx.ParseTimeExceededError{parse_time: parse_time}}

  defp native_result({:error, {:parse_memory_exceeded, parse_memory}}, _input),
    do: {:error, %MDEx.ParseMemoryExceededError{parse_memory: parse_memory}}

  defp native_result(:lumis_not_enabled, _input), do: highlight_error(lumis_not_enabled_message())

  defp native_result(:syntect_not_enabled, _input) do
    highlight_error("""
    Syntect is not enabled.

    Comrak tried to syntax highlight a code block with Syntect, but this NIF was not compiled with Syntect support.

    Enable it in your config:

        config :mdex_native, syntax_highlighter: :syntect

    """)
  end

  defp native_result({:error, :invalid_utf8}, markdown),
    do: {:error, MDEx.InvalidInputError.exception(reason: :invalid_utf8, found: markdown)}

  defp native_result({:error, :invalid_document}, document),
    do: {:error, %MDEx.DecodeError{document: document}}

  defp native_result(value, _input), do: {:ok, value}

  @spec highlight_error(String.t()) :: {:error, MDEx.SyntaxHighlightError.t()}
  defp highlight_error(message), do: {:error, %MDEx.SyntaxHighlightError{message: message}}

  @spec unwrap!({:ok, value} | {:error, Exception.t()}) :: value
        when value: String.t() | MDEx.Parser.document() | MDExNative.Options.t()
  defp unwrap!({:ok, value}), do: value
  defp unwrap!({:error, error}), do: raise(error)

  @spec lumis_not_enabled_message() :: String.t()
  defp lumis_not_enabled_message do
    """
    Lumis is not enabled.

    Comrak tried to syntax highlight a code block with Lumis, but this NIF was not compiled with Lumis support.

    Enable it in your config:

        config :mdex_native, syntax_highlighter: :lumis

    And add a parser package to your deps for every language you highlight:

        {:lumis_wasm_elixir, "~> 0.26"}

    """
  end
end
