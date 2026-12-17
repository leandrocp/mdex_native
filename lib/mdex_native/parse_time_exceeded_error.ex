defmodule MDExNative.ParseTimeExceededError do
  @moduledoc deprecated:
               "Use MDEx.ParseTimeExceededError. MDExNative.ParseTimeExceededError is removed in 0.5.0."
  @moduledoc """
  Markdown parsing ran past the `budget: [parse_time: milliseconds]` option.

  `:parse_time` is the limit that was exceeded, in milliseconds.
  """

  defexception [:parse_time]

  @type t() :: %__MODULE__{parse_time: pos_integer()}

  @impl true
  def message(%__MODULE__{parse_time: parse_time}) do
    "Markdown parsing exceeded its #{parse_time} ms time limit"
  end
end
