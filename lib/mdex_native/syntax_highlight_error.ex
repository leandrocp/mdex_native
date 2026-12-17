defmodule MDExNative.SyntaxHighlightError do
  @moduledoc deprecated:
               "Use MDEx.SyntaxHighlightError. MDExNative.SyntaxHighlightError is removed in 0.5.0."
  @moduledoc """
  Syntax highlighting failed, or the requested highlighter is not compiled in.
  """

  defexception [:message]

  @type t() :: %__MODULE__{message: String.t()}
end
