defmodule MDExNative.SyntaxHighlight do
  @moduledoc false

  @typep value ::
           String.t()
           | atom()
           | number()
           | Range.t()
           | [value() | {atom(), value()}]
           | {atom(), value()}
           | {atom(), value(), value()}
           | %{optional(atom() | String.t()) => value()}

  @typep formatter :: atom() | {atom(), keyword(value()) | %{optional(atom()) => value()}}

  @spec native(keyword(value()) | %{optional(atom()) => value()}) ::
          keyword(value()) | %{optional(atom()) => value()} | no_return()
  def native(value) do
    if list = improper_list(value), do: invalid!("expected a proper list, got: #{inspect(list)}")

    cond do
      is_map(value) -> legacy(value)
      value[:engine] == :makeup -> Map.new(value)
      true -> syntax_highlight_options(value)
    end
  end

  @spec improper_list(value()) :: nonempty_improper_list(value(), value()) | nil
  defp improper_list(value) when is_list(value) do
    if List.improper?(value), do: value, else: Enum.find_value(value, &improper_list/1)
  end

  defp improper_list(value) when is_tuple(value), do: value |> Tuple.to_list() |> improper_list()
  defp improper_list(value) when is_map(value), do: value |> Map.to_list() |> improper_list()
  defp improper_list(_value), do: nil

  @spec invalid!(String.t()) :: no_return()
  defp invalid!(message),
    do: raise(ArgumentError, "invalid value for :syntax_highlight option: " <> message)

  @spec syntax_highlight_options(keyword(value())) :: %{optional(atom()) => value()}
  defp syntax_highlight_options(options) do
    engine = Keyword.get(options, :engine, :lumis)

    cond do
      Keyword.has_key?(options, :opts) ->
        options
        |> Map.new(fn
          {:opts, opts} when is_list(opts) -> {:opts, normalize_opts(engine, opts)}
          {:opts, %{} = opts} -> {:opts, legacy_opts(opts)}
          option -> syntax_highlight_option(option)
        end)
        |> Map.put(:engine, engine)

      Keyword.has_key?(options, :formatter) or Keyword.has_key?(options, :inline_code) ->
        {inline_code, opts} =
          options |> Keyword.delete(:engine) |> Keyword.pop(:inline_code, true)

        %{engine: engine, opts: normalize_opts(engine, opts), inline_code: inline_code}

      true ->
        Map.new(options, &syntax_highlight_option/1)
    end
  end

  @spec normalize_opts(atom(), keyword(value()) | [value()]) ::
          keyword(value()) | %{optional(atom()) => value()} | no_return()
  defp normalize_opts(engine, opts) do
    if not Keyword.keyword?(opts) do
      invalid!(
        "invalid value for :opts option: expected a keyword list or a map, got: #{inspect(opts)}"
      )
    end

    if engine == :lumis, do: opts, else: Map.new(opts, &syntax_highlight_option/1)
  end

  @spec legacy(%{optional(atom()) => value()}) :: %{optional(atom()) => value()}
  def legacy(%{opts: %{} = opts} = options),
    do: %{options | opts: legacy_opts(opts)}

  def legacy(%{formatter: _} = options), do: legacy_opts(options)
  def legacy(options), do: options

  @spec legacy_opts(%{optional(atom()) => value()}) :: %{optional(atom()) => value()}
  defp legacy_opts(%{formatter: formatter} = opts),
    do: %{opts | formatter: legacy_formatter(formatter)}

  defp legacy_opts(opts), do: opts

  @spec legacy_formatter(formatter()) :: formatter()
  defp legacy_formatter({name, %{} = opts}) when is_atom(name),
    do: {name, Enum.map(opts, &legacy_formatter_option/1)}

  defp legacy_formatter(formatter), do: formatter

  @spec legacy_formatter_option({atom(), value()}) :: {atom(), value()}
  defp legacy_formatter_option({key, {:string, value}}) when key in [:theme, :background],
    do: {key, value}

  defp legacy_formatter_option({:theme, {:theme, theme}}), do: {:theme, theme}

  defp legacy_formatter_option({:themes, %{} = themes}),
    do: {:themes, Enum.map(themes, fn {id, theme} -> {legacy_key(id), theme} end)}

  defp legacy_formatter_option({:header, %{open_tag: open_tag, close_tag: close_tag}}),
    do: {:header, %{open_tag: open_tag, close_tag: close_tag}}

  defp legacy_formatter_option({:highlight_lines, %{lines: lines} = highlight_lines}) do
    highlight_lines =
      highlight_lines
      |> Map.delete(:__struct__)
      |> Map.put(:lines, Enum.map(lines, &legacy_line/1))
      |> Map.replace_lazy(:style, &legacy_line_style/1)

    {:highlight_lines, highlight_lines}
  end

  defp legacy_formatter_option(option), do: option

  @spec legacy_key(String.t() | atom()) :: atom()
  defp legacy_key(key) when is_binary(key), do: String.to_existing_atom(key)
  defp legacy_key(key), do: key

  @spec legacy_line(
          {:single, pos_integer()}
          | {:range, %{start: integer(), end: integer(), step: integer()}}
          | pos_integer()
          | Range.t()
        ) ::
          pos_integer() | Range.t()
  defp legacy_line({:single, line}), do: line

  defp legacy_line({:range, %{start: first, end: last, step: step}}),
    do: Range.new(first, last, step)

  defp legacy_line(line), do: line

  @spec legacy_line_style({:style, %{style: String.t()}} | String.t() | atom()) ::
          String.t() | atom()
  defp legacy_line_style({:style, %{style: style}}), do: style
  defp legacy_line_style(style), do: style

  @spec syntax_highlight_option({atom(), value()}) :: {atom(), value()}
  defp syntax_highlight_option({:formatter, {formatter, opts}}) when is_list(opts) do
    {:formatter, {formatter, Map.new(opts)}}
  end

  defp syntax_highlight_option(option), do: option
end
