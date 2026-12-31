defmodule MDExNative.Render do
  @moduledoc false

  @spec parse_document(String.t(), MDExNative.Options.input() | MDEx.Options.t()) ::
          {:ok, MDEx.Root.t()}
          | {:error, NimbleOptions.ValidationError.t() | MDEx.Parser.markdown_error()}
  def parse_document(markdown, options) do
    with {:ok, options} <- native_options(options) do
      markdown |> MDExNative.Native.parse_document(options) |> native_result(markdown)
    end
  end

  @spec markdown_to_html(String.t(), MDExNative.Options.input() | MDEx.Options.t()) ::
          {:ok, String.t()}
          | {:error, NimbleOptions.ValidationError.t() | MDEx.Parser.markdown_error()}
  def markdown_to_html(markdown, options) do
    with {:ok, options} <- native_options(options),
         {:ok, options} <- highlight(markdown, options) do
      markdown
      |> MDExNative.Native.markdown_to_html_with_options(options)
      |> native_result(markdown)
    end
  end

  @spec document_to_html(MDEx.Root.t(), MDExNative.Options.input() | MDEx.Options.t()) ::
          {:ok, String.t()}
          | {:error, NimbleOptions.ValidationError.t() | MDEx.Parser.document_error()}
  def document_to_html(document, options) do
    with {:ok, options} <- native_options(options),
         {:ok, options} <- highlight(document, options) do
      document
      |> MDExNative.Native.document_to_html_with_options(options)
      |> native_result(document)
    end
  end

  @spec markdown_to_xml(String.t(), MDExNative.Options.input() | MDEx.Options.t()) ::
          {:ok, String.t()}
          | {:error, NimbleOptions.ValidationError.t() | MDEx.Parser.markdown_error()}
  def markdown_to_xml(markdown, options) do
    with {:ok, options} <- native_options(options) do
      markdown
      |> MDExNative.Native.markdown_to_xml_with_options(options)
      |> native_result(markdown)
    end
  end

  @spec document_to_xml(MDEx.Root.t(), MDExNative.Options.input() | MDEx.Options.t()) ::
          {:ok, String.t()}
          | {:error, NimbleOptions.ValidationError.t() | MDEx.Parser.document_error()}
  def document_to_xml(document, options) do
    with {:ok, options} <- native_options(options) do
      document
      |> MDExNative.Native.document_to_xml_with_options(options)
      |> native_result(document)
    end
  end

  @spec document_to_commonmark(
          MDEx.Root.t(),
          MDExNative.Options.input() | MDEx.Options.t()
        ) ::
          {:ok, String.t()}
          | {:error, NimbleOptions.ValidationError.t() | MDEx.Parser.document_error()}
  def document_to_commonmark(document, options) do
    with {:ok, options} <- native_options(options) do
      document
      |> MDExNative.Native.document_to_commonmark_with_options(options)
      |> native_result(document)
    end
  end

  @spec native_options(MDExNative.Options.input() | MDEx.Options.t()) ::
          {:ok, MDExNative.Options.t() | MDEx.Options.t() | map()}
          | {:error, NimbleOptions.ValidationError.t()}
  defp native_options(options) do
    MDExNative.Application.configure_lumis_store()
    MDExNative.Options.native(options)
  end

  # The NIF can't call Elixir while it renders, so makeup highlights the code
  # of the source first, and the NIF writes the HTML in its place.
  @spec highlight(
          String.t() | MDEx.Root.t(),
          MDExNative.Options.t() | MDEx.Options.t() | map()
        ) ::
          {:ok, MDExNative.Options.t() | MDEx.Options.t() | map()}
          | {:error,
             NimbleOptions.ValidationError.t()
             | MDEx.Parser.markdown_error()
             | MDEx.Parser.document_error()}
  defp highlight(source, %{syntax_highlight: %{engine: :makeup} = syntax_highlight} = options) do
    with {:ok, makeup} <- MDExNative.Makeup.validate(syntax_highlight[:opts]),
         :ok <- makeup_available(),
         :ok <- MDExNative.Makeup.start(),
         {:ok, spans} <-
           source |> MDExNative.Native.code_spans(options) |> native_result(source) do
      htmls =
        for {lang, code} = span <- spans,
            {:ok, html} <- [MDExNative.Makeup.highlight(code, lang, makeup)],
            do: {span, html}

      opts = %{
        attributes: [{"class", makeup.css_class}],
        highlighted: Enum.group_by(htmls, &elem(&1, 0), &elem(&1, 1))
      }

      {:ok, %{options | syntax_highlight: Map.put(syntax_highlight, :opts, opts)}}
    end
  end

  defp highlight(_source, options), do: {:ok, options}

  @spec makeup_available() :: :ok | {:error, MDEx.SyntaxHighlightError.t()}
  defp makeup_available do
    if MDExNative.Makeup.available?() do
      :ok
    else
      highlight_error("""
      makeup is not installed.

      Add it to your deps, with a lexer package for every language you highlight:

          {:makeup, "~> 1.2"},
          {:makeup_elixir, "~> 1.0"}

      """)
    end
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
          | MDEx.Root.t()
          | [{lang :: String.t(), code :: String.t()}],
          String.t() | MDEx.Root.t()
        ) ::
          {:ok, String.t() | MDEx.Root.t() | [{lang :: String.t(), code :: String.t()}]}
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

  @spec lumis_not_enabled_message() :: String.t()
  defp lumis_not_enabled_message do
    """
    Lumis is not enabled.

    Comrak tried to syntax highlight a code block with Lumis, but this NIF was not compiled with Lumis support.

    Enable it in your config:

        config :mdex_native, syntax_highlighter: :lumis

    And add the Lumis parsers to your deps:

        {:lumis_wasm_bundle_common, "~> 0.1"}

    The bundle has 20 common languages. Others, such as Ruby, need their own package:

        https://docs.lumis.sh/reference/languages

    """
  end
end
