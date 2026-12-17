defmodule MDExNative.InvalidInputError do
  @moduledoc deprecated:
               "Use MDEx.InvalidInputError. MDExNative.InvalidInputError is removed in 0.5.0."
  @moduledoc """
  The NIF couldn't read its input.

  `:reason` is `:invalid_utf8` for Markdown that isn't valid UTF-8, or
  `:invalid_document` for a document with a node or field it can't decode.
  """

  defexception [:reason]

  @type t() :: %__MODULE__{reason: :invalid_utf8 | :invalid_document}

  @impl true
  def message(%__MODULE__{reason: :invalid_utf8}), do: "Markdown is not valid UTF-8"
  def message(%__MODULE__{reason: :invalid_document}), do: "document could not be decoded"
end
