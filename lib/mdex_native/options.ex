defmodule MDExNative.Options do
  @contract_path Application.app_dir(:mdex_core, "priv/options.exs")
  @external_resource @contract_path
  {contract, _binding} = Code.eval_file(@contract_path)

  @contract contract
  @groups [:extension, :parse, :render, :budget]

  group_schema = fn group ->
    for {key, spec} <- Map.fetch!(contract, group) do
      type =
        case {spec[:type], spec[:default]} do
          {:boolean, _default} -> :boolean
          {:string, _default} -> {:or, [{:custom, __MODULE__, :utf8, []}, nil]}
          {{:enum, atoms}, _default} -> {:in, atoms}
          {{:integer, range}, nil} -> {:or, [{:in, range}, nil]}
          {{:integer, range}, _default} -> {:in, range}
        end

      {key, [type: type, default: spec[:default], doc: spec[:doc]]}
    end
  end

  @schema NimbleOptions.new!(
            extension: [
              type: :keyword_list,
              keys: group_schema.(:extension),
              default: [],
              doc:
                "Extensions, as a keyword list, a map or `nil`. See comrak's [Extension](https://docs.rs/comrak/latest/comrak/options/struct.Extension.html)."
            ],
            parse: [
              type: :keyword_list,
              keys: group_schema.(:parse),
              default: [],
              doc:
                "Parsing behavior, as a keyword list, a map or `nil`. See comrak's [Parse](https://docs.rs/comrak/latest/comrak/options/struct.Parse.html)."
            ],
            render: [
              type: :keyword_list,
              keys: group_schema.(:render),
              default: [],
              doc:
                "Rendering behavior, as a keyword list, a map or `nil`. See comrak's [Render](https://docs.rs/comrak/latest/comrak/options/struct.Render.html)."
            ],
            syntax_highlight: [
              type: {:or, [{:custom, __MODULE__, :syntax_highlight, []}, nil, {:in, [false]}]},
              default: nil,
              doc:
                "Syntax highlighting of code blocks, as a keyword list or a map with `:engine` (`:lumis` or `:syntect`), `:opts` and `:inline_code`. `nil` and `false` turn it off. The Lumis options inside `:opts` are checked when a code block is rendered."
            ],
            sanitize: [
              type:
                {:or,
                 [
                   nil,
                   {:in, [false, :default, :clean]},
                   {:tuple, [{:in, [:custom]}, :map]},
                   :keyword_list
                 ]},
              default: nil,
              doc:
                "Sanitizes the HTML with ammonia: `:default` or `:clean` with the default allowlists, a keyword list of allowlist changes, or `{:custom, map}`. `nil` and `false` turn it off. Only its shape is checked: a wrong allowlist raises, from `validate/1` or when the options are used."
            ],
            budget: [
              type: :keyword_list,
              keys: group_schema.(:budget),
              default: [],
              doc: "Limits on the parse, as a keyword list, a map or `nil`."
            ]
          )

  @moduledoc deprecated: "Use MDEx.Options from mdex_core, which every MDExNative function takes"
  @moduledoc """
  Options for every function of `MDExNative.Comrak`, which is deprecated with this module.
  The functions of `MDExNative` take `MDEx.Options` from mdex_core.

  Validate options once with `validate!/1` and pass the struct to every call:

      options = MDExNative.Options.validate!(extension: [table: true])
      MDExNative.Comrak.markdown_to_html(markdown, options)

  A keyword list or a map works too, and is validated on each call. An invalid option returns
  `{:error, %NimbleOptions.ValidationError{}}`.

  ## Options

  #{NimbleOptions.docs(@schema)}
  """

  value_type = fn spec ->
    case {spec[:type], spec[:default]} do
      {:boolean, _default} -> quote(do: boolean())
      {:string, _default} -> quote(do: String.t() | nil)
      {{:enum, atoms}, _default} -> atoms |> Enum.reverse() |> Enum.reduce(&{:|, [], [&1, &2]})
      {{:integer, _range}, nil} -> quote(do: non_neg_integer() | nil)
      {{:integer, _range}, _default} -> quote(do: non_neg_integer())
    end
  end

  group_type = fn group ->
    {:%{}, [], for({key, spec} <- Map.fetch!(contract, group), do: {key, value_type.(spec)})}
  end

  @typedoc "The `extension:` options."
  @type extension :: unquote(group_type.(:extension))

  @typedoc "The `parse:` options."
  @type parse :: unquote(group_type.(:parse))

  @typedoc "The `render:` options."
  @type render :: unquote(group_type.(:render))

  @typedoc "The `budget:` options."
  @type budget :: unquote(group_type.(:budget))

  @typedoc "The `syntax_highlight:` option."
  @type syntax_highlight :: map() | keyword() | false | nil

  @typedoc "The `sanitize:` option."
  @type sanitize :: :clean | {:custom, map()} | nil

  @typedoc "The validated options."
  @type t :: %__MODULE__{
          extension: extension(),
          parse: parse(),
          render: render(),
          syntax_highlight: syntax_highlight(),
          sanitize: sanitize(),
          budget: budget()
        }

  @typep not_options ::
           atom() | number() | bitstring() | tuple() | pid() | port() | reference() | fun()

  @typedoc "One option, such as `extension: [table: true]`."
  @type option :: unquote(NimbleOptions.option_typespec(@schema))

  @typedoc "Options as a `MDExNative.Options` struct, a keyword list or a map."
  @type input :: t() | [option()] | map()

  defaults =
    Map.new(@groups, fn group ->
      {group, Map.new(Map.fetch!(contract, group), fn {key, spec} -> {key, spec[:default]} end)}
    end)

  defstruct extension: defaults.extension,
            parse: defaults.parse,
            render: defaults.render,
            syntax_highlight: nil,
            sanitize: nil,
            budget: defaults.budget

  @doc """
  The options contract shared with MDEx.
  """
  @deprecated "Use MDEx.Options.contract/0 instead."
  @spec contract() :: %{required(atom()) => keyword()}
  def contract, do: @contract

  @doc """
  The `NimbleOptions` schema of the options.
  """
  @deprecated "Use MDEx.Options.schema/0 instead."
  @spec schema() :: NimbleOptions.t()
  def schema, do: @schema

  @doc """
  Validates `options` and returns them as a struct, with comrak's default for every option left out.
  """
  @deprecated "Use MDEx.Options.validate/1 instead."
  @spec validate(input()) ::
          {:ok, t()} | {:error, NimbleOptions.ValidationError.t()}
  def validate(%__MODULE__{} = options), do: {:ok, options}

  def validate(options) when is_list(options) or is_map(options) do
    case put_all(pairs(options), %__MODULE__{}) do
      {:ok, validated} -> {:ok, validated}
      :error -> validate_with_schema(options)
    end
  end

  def validate(options), do: validate_with_schema(options)

  @doc """
  Same as `validate/1`, but raises `NimbleOptions.ValidationError`.
  """
  @deprecated "Use MDEx.Options.validate!/1 instead."
  @spec validate!(input()) :: t()
  def validate!(options) do
    case validate(options) do
      {:ok, validated} -> validated
      {:error, error} -> raise error
    end
  end

  # A struct goes to the NIF as it is. Other options are checked, and only the
  # keys given are sent, so the NIF leaves the rest at comrak's defaults.
  @doc false
  @spec native(input() | MDEx.Options.t() | not_options()) ::
          {:ok, t() | MDEx.Options.t() | map()} | {:error, NimbleOptions.ValidationError.t()}
  def native(%__MODULE__{} = options), do: {:ok, options}

  def native(%MDEx.Options{syntax_highlight: syntax_highlight, sanitize: sanitize} = options) do
    {:ok,
     %{
       options
       | syntax_highlight:
           if(syntax_highlight in [nil, false],
             do: syntax_highlight,
             else: native_syntax_highlight(syntax_highlight)
           ),
         sanitize: sanitize_value(sanitize)
     }}
  end

  def native(options) do
    with {:ok, validated} <- validate(options) do
      {:ok,
       options
       |> pairs()
       |> Map.new()
       |> Map.new(fn {key, value} -> {key, native_value(key, value, validated)} end)}
    end
  end

  defp native_value(group, map, _validated) when group in @groups and is_map(map), do: map
  defp native_value(group, value, _validated) when group in @groups, do: Map.new(pairs(value))
  defp native_value(key, _value, validated), do: Map.fetch!(validated, key)

  defp put_all([], acc), do: {:ok, acc}

  defp put_all([{key, value} | rest], acc) do
    case put(key, value, acc) do
      {:ok, acc} -> put_all(rest, acc)
      :error -> :error
    end
  end

  defp put_all(_options, _acc), do: :error

  defp pairs(nil), do: []
  defp pairs(map) when is_map(map), do: Map.to_list(map)
  defp pairs(value), do: value

  defp put(group, map, acc) when group in @groups and is_map(map) do
    defaults = group_defaults(group)

    cond do
      not :maps.fold(fn key, value, valid -> valid and valid?(group, key, value) end, true, map) ->
        :error

      map_size(map) == map_size(defaults) ->
        {:ok, %{acc | group => map}}

      true ->
        {:ok, %{acc | group => Map.merge(defaults, map)}}
    end
  end

  defp put(group, value, acc) when group in @groups do
    case put_group(group, pairs(value), group_defaults(group)) do
      {:ok, map} -> {:ok, %{acc | group => map}}
      :error -> :error
    end
  end

  defp put(:syntax_highlight, value, acc) when value in [nil, false],
    do: {:ok, %{acc | syntax_highlight: value}}

  defp put(:syntax_highlight, value, acc) when is_list(value) or is_map(value) do
    case syntax_highlight(value) do
      {:ok, value} ->
        {:ok, %{acc | syntax_highlight: native_syntax_highlight(value)}}

      {:error, _message} ->
        :error
    end
  end

  defp put(:sanitize, value, acc) when value in [nil, false, :default, :clean],
    do: {:ok, %{acc | sanitize: sanitize_value(value)}}

  defp put(:sanitize, {:custom, map} = value, acc) when is_map(map) do
    if Enum.all?(Map.keys(map), &is_atom/1),
      do: {:ok, %{acc | sanitize: sanitize_value(value)}},
      else: :error
  end

  defp put(:sanitize, value, acc) when is_list(value) do
    if Keyword.keyword?(value), do: {:ok, %{acc | sanitize: sanitize_value(value)}}, else: :error
  end

  defp put(_key, _value, _acc), do: :error

  defp put_group(_group, [], acc), do: {:ok, acc}

  defp put_group(group, [{key, value} | rest], acc) do
    if valid?(group, key, value), do: put_group(group, rest, %{acc | key => value}), else: :error
  end

  defp put_group(_group, _value, _acc), do: :error

  for group <- @groups do
    defp group_defaults(unquote(group)), do: unquote(Macro.escape(Map.fetch!(defaults, group)))
  end

  for group <- @groups, {key, spec} <- Map.fetch!(contract, group) do
    case spec[:type] do
      :boolean ->
        defp valid?(unquote(group), unquote(key), value) when is_boolean(value), do: true

      :string ->
        defp valid?(unquote(group), unquote(key), nil), do: true

        defp valid?(unquote(group), unquote(key), value) when is_binary(value),
          do: String.valid?(value)

      {:enum, atoms} ->
        defp valid?(unquote(group), unquote(key), value) when value in unquote(atoms), do: true

      {:integer, first..last//1} ->
        if spec[:default] == nil, do: defp(valid?(unquote(group), unquote(key), nil), do: true)

        defp valid?(unquote(group), unquote(key), value)
             when is_integer(value) and value >= unquote(first) and value <= unquote(last),
             do: true
    end
  end

  defp valid?(_group, _key, _value), do: false

  defp native_syntax_highlight(value) when is_list(value),
    do: MDExNative.SyntaxHighlight.native(last_occurrences(value))

  defp native_syntax_highlight(value), do: MDExNative.SyntaxHighlight.native(value)

  defp last_occurrences(keyword),
    do: keyword |> Enum.reverse() |> Enum.uniq_by(&elem(&1, 0)) |> Enum.reverse()

  defp sanitize_value(false), do: nil
  defp sanitize_value(value), do: MDExNative.Sanitize.normalize(value)

  @doc false
  @spec validate_with_schema([option()] | map() | not_options()) ::
          {:ok, t()} | {:error, NimbleOptions.ValidationError.t()}
  def validate_with_schema(options) do
    with {:ok, options} <- top_level(options),
         {:ok, grouped} <- proper_groups(Enum.map(options, &group/1)),
         {:ok, validated} <- NimbleOptions.validate(grouped, @schema) do
      {:ok, from_keyword(validated)}
    end
  end

  defp top_level(options) do
    case if(is_nil(options), do: :error, else: to_keyword(options)) do
      {:ok, options} ->
        {:ok, options}

      :error ->
        {:error,
         %NimbleOptions.ValidationError{
           keys_path: [],
           value: options,
           message: "expected a keyword list or a map with atom keys, got: #{inspect(options)}"
         }}
    end
  end

  defp proper_groups(grouped) do
    case Enum.find(grouped, fn {_key, value} -> is_list(value) and List.improper?(value) end) do
      nil ->
        {:ok, grouped}

      {key, value} ->
        {:error,
         %NimbleOptions.ValidationError{
           key: key,
           keys_path: [],
           value: value,
           message: "expected a keyword list for #{inspect(key)}, got: #{inspect(value)}"
         }}
    end
  end

  # The struct for options `NimbleOptions.validate/2` returned over `schema/0`.
  @doc false
  @spec from_keyword(keyword()) :: t()
  def from_keyword(validated) do
    syntax_highlight =
      case Keyword.fetch!(validated, :syntax_highlight) do
        value when value in [nil, false] -> value
        value -> native_syntax_highlight(value)
      end

    %__MODULE__{
      extension: Map.new(Keyword.fetch!(validated, :extension)),
      parse: Map.new(Keyword.fetch!(validated, :parse)),
      render: Map.new(Keyword.fetch!(validated, :render)),
      syntax_highlight: syntax_highlight,
      sanitize: sanitize_value(Keyword.fetch!(validated, :sanitize)),
      budget: Map.new(Keyword.fetch!(validated, :budget))
    }
  end

  defp group({key, value})
       when key in @groups and (is_list(value) or is_map(value) or is_nil(value)) do
    case to_keyword(value) do
      {:ok, keyword} -> {key, keyword}
      :error -> {key, value}
    end
  end

  defp group(pair), do: pair

  defp to_keyword(nil), do: {:ok, []}

  defp to_keyword(map) when is_map(map),
    do: if(Enum.all?(Map.keys(map), &is_atom/1), do: {:ok, Map.to_list(map)}, else: :error)

  defp to_keyword(list) when is_list(list),
    do: if(Keyword.keyword?(list), do: {:ok, list |> Map.new() |> Map.to_list()}, else: :error)

  defp to_keyword(_value), do: :error

  @doc false
  @spec syntax_highlight(term()) :: {:ok, keyword() | map()} | {:error, String.t()}
  def syntax_highlight(value) when is_list(value) or is_map(value) do
    with {:ok, keyword} <- to_keyword(value),
         true <- Keyword.get(keyword, :engine) in [nil, :lumis, :syntect],
         true <- Keyword.get(keyword, :inline_code) in [nil, true, false] do
      {:ok, value}
    else
      _ ->
        {:error,
         "expected a keyword list or a map with :engine as :lumis or :syntect and :inline_code as a boolean, got: #{inspect(value)}"}
    end
  end

  def syntax_highlight(value),
    do: {:error, "expected a keyword list or a map, got: #{inspect(value)}"}

  @doc false
  @spec utf8(term()) :: {:ok, String.t()} | {:error, String.t()}
  def utf8(value) when is_binary(value) do
    if String.valid?(value),
      do: {:ok, value},
      else: {:error, "expected a UTF-8 string, got: #{inspect(value)}"}
  end

  def utf8(value), do: {:error, "expected a string, got: #{inspect(value)}"}
end
