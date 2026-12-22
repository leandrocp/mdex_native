defmodule MDExNative.Makeup do
  @moduledoc false

  alias Makeup.Registry

  @compile {:no_warn_undefined, [Makeup, Registry]}

  @started {__MODULE__, :started}

  @options_schema NimbleOptions.new!(
                    opts: [
                      type: :keyword_list,
                      keys: [
                        formatter_options: [type: :keyword_list, default: []],
                        lexer_options: [type: :keyword_list, default: []]
                      ]
                    ]
                  )

  @formatter_options_schema NimbleOptions.new!(
                              css_class: [type: :string, default: "highlight"],
                              highlight_tag: [type: :string]
                            )

  @typedoc """
  The options of `Makeup.highlight/2`, and the class of `<pre>`, or of `<code>` for inline code.
  """
  @type t :: %{css_class: String.t(), formatter_options: keyword(), lexer_options: keyword()}

  @doc """
  Whether makeup is installed.
  """
  @spec available?() :: boolean()
  def available?, do: Code.ensure_loaded?(Makeup)

  @doc """
  Validates the `opts:` of `syntax_highlight: [engine: :makeup, opts: opts]`.
  """
  @spec validate(keyword() | map() | nil) ::
          {:ok, t()} | {:error, NimbleOptions.ValidationError.t()}
  def validate(nil), do: validate([])

  def validate(opts) when is_map(opts) and not is_struct(opts),
    do: opts |> Map.to_list() |> validate()

  def validate(opts) do
    with {:ok, [opts: opts]} <- validate([opts: opts], @options_schema, [:syntax_highlight]),
         formatter_options = Keyword.take(opts[:formatter_options], [:css_class, :highlight_tag]),
         {:ok, formatter_options} <-
           validate(formatter_options, @formatter_options_schema, [
             :syntax_highlight,
             :opts,
             :formatter_options
           ]),
         do: {:ok, opts |> Map.new() |> Map.put(:css_class, formatter_options[:css_class])}
  end

  @spec validate(keyword(), NimbleOptions.t(), [atom()]) ::
          {:ok, keyword()} | {:error, NimbleOptions.ValidationError.t()}
  defp validate(options, schema, path) do
    with {:error, error} <- NimbleOptions.validate(options, schema),
         do: {:error, %{error | keys_path: path ++ error.keys_path}}
  end

  @doc """
  The HTML makeup writes for `code`, or `:error` when `lang` has no lexer or its lexer raises. Call `start/0` first.
  """
  @spec highlight(code :: String.t(), lang :: String.t(), t()) :: {:ok, String.t()} | :error
  def highlight(code, lang, %{formatter_options: formatter_options, lexer_options: lexer_options}) do
    with {:ok, {lexer, registered_options}} <- lang |> String.downcase() |> registered_lexer() do
      lexer_options = Keyword.merge(registered_options, lexer_options)

      {:ok,
       Makeup.highlight_inner_html(code,
         lexer: lexer,
         lexer_options: lexer_options,
         formatter_options: formatter_options
       )}
    end
  rescue
    _error -> :error
  end

  @spec registered_lexer(String.t()) :: {:ok, {module(), keyword()}} | :error
  defp registered_lexer(lang) do
    with :error <- Registry.fetch_lexer_by_name(lang), do: Registry.fetch_lexer_by_extension(lang)
  end

  @doc """
  Starts makeup, and the makeup lexer applications on the code path when the code path changed since the last call
  that started them all.
  """
  @spec start() :: :ok
  def start do
    with {:ok, _started} <- Application.ensure_all_started(:makeup),
         path = :code.get_path(),
         true <- :persistent_term.get(@started, nil) != path do
      results =
        for dir <- path, "makeup_" <> _ = app <- [dir |> Path.dirname() |> Path.basename()] do
          app |> String.split("-") |> hd() |> String.to_atom() |> Application.ensure_all_started()
        end

      if Enum.all?(results, &match?({:ok, _started}, &1)),
        do: :persistent_term.put(@started, path)
    end

    :ok
  end
end
