defmodule MDExNative do
  @external_resource "README.md"
  @moduledoc File.read!("README.md")

  @behaviour MDEx.Parser

  alias MDExNative.Ammonia
  alias MDExNative.Comrak

  @typedoc "Options as a `MDExNative.Options` struct, a keyword list or a map."
  @type options :: MDExNative.Options.t() | [MDExNative.Options.option()] | map()

  @impl true
  @spec validate_options(MDEx.Parser.options_input()) ::
          {:ok, MDExNative.Options.t()} | {:error, NimbleOptions.ValidationError.t()}
  defdelegate validate_options(options), to: MDExNative.Options, as: :validate

  @impl true
  @spec parse_document(String.t(), MDExNative.Options.t()) ::
          {:ok, MDEx.Parser.document()} | {:error, MDEx.Parser.markdown_error()}
  defdelegate parse_document(markdown, options), to: Comrak

  @impl true
  @spec markdown_to_html(String.t(), MDExNative.Options.t()) ::
          {:ok, String.t()} | {:error, MDEx.Parser.markdown_error()}
  defdelegate markdown_to_html(markdown, options), to: Comrak

  @impl true
  @spec markdown_to_xml(String.t(), MDExNative.Options.t()) ::
          {:ok, String.t()} | {:error, MDEx.Parser.markdown_error()}
  defdelegate markdown_to_xml(markdown, options), to: Comrak

  @impl true
  @spec document_to_html(MDEx.Parser.document(), MDExNative.Options.t()) ::
          {:ok, String.t()} | {:error, MDEx.Parser.document_error()}
  defdelegate document_to_html(document, options), to: Comrak

  @impl true
  @spec document_to_xml(MDEx.Parser.document(), MDExNative.Options.t()) ::
          {:ok, String.t()} | {:error, MDEx.Parser.document_error()}
  defdelegate document_to_xml(document, options), to: Comrak

  @impl true
  @spec document_to_commonmark(MDEx.Parser.document(), MDExNative.Options.t()) ::
          {:ok, String.t()} | {:error, MDEx.Parser.document_error()}
  defdelegate document_to_commonmark(document, options), to: Comrak

  @impl true
  @spec anchorize(String.t()) :: String.t()
  defdelegate anchorize(text), to: Comrak

  @impl true
  @spec dangerous_url?(String.t()) :: boolean()
  defdelegate dangerous_url?(url), to: Comrak

  @impl true
  @spec safe_html(String.t(), MDEx.Parser.safe_html_options()) :: String.t()
  defdelegate safe_html(html, options), to: Ammonia
end
