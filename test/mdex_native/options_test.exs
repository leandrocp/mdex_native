defmodule MDExNative.OptionsTest do
  use ExUnit.Case, async: false
  use ExUnitProperties

  alias MDExNative.Options

  @contract Options.contract()
  @groups [:extension, :parse, :render, :budget]

  @cases_0_4_0 [
    {[], :ok},
    {%{}, :ok},
    {[extension: [table: true], parse: [smart: true], render: [unsafe: true]], :ok},
    {%{extension: %{table: true}, render: %{list_style: :star}}, :ok},
    {[extension: nil, parse: nil, render: nil, budget: nil], :ok},
    {[extension: [header_id_prefix: nil, front_matter_delimiter: "---"]], :ok},
    {[render: [width: 0, ol_width: 18_446_744_073_709_551_615]], :ok},
    {[budget: [parse_time: 100, parse_memory: nil]], :ok},
    {[syntax_highlight: nil], :ok},
    {[sanitize: nil], :ok},
    {[sanitize: false], :ok},
    {[sanitize: :default], :ok},
    {[sanitize: :clean], :ok},
    {[sanitize: {:custom, %{}}], :ok},
    {[sanitize: {:custom, %{tags: %{rm: ["h1"]}}}], :ok},
    {[sanitize: [rm_tags: ["h1"], add_tags: ["x-y"]]], :ok},
    {[extension: [nope: true]], {:error, [:extension], [:nope]}},
    {[nope: 1], {:error, [], [:nope]}},
    {[extension: "x"], {:error, [], :extension}},
    {%{"extension" => %{}}, {:error, [], nil}},
    {nil, {:error, [], nil}},
    {:x, {:error, [], nil}},
    {[extension: [{:table, true} | :x]], {:error, [], :extension}},
    {[extension: [{:table, true} | nil]], {:error, [], :extension}},
    {[{:extension, []} | %{parse: []}], {:error, [], nil}},
    {[sanitize: {:custom, %{"a" => 1}}], {:error, [], :sanitize}},
    {[extension: [table: nil]], {:error, [:extension], :table}},
    {[extension: [table: 1]], {:error, [:extension], :table}},
    {[extension: [table: true], extension: [table: 1]], {:error, [:extension], :table}},
    {[extension: [table: 1], extension: [table: true]], :ok},
    {[extension: [table: 1, table: true]], :ok},
    {[extension: [image_url_rewriter: <<255>>]], {:error, [:extension], :image_url_rewriter}},
    {[extension: [header_id_prefix: :x]], {:error, [:extension], :header_id_prefix}},
    {[parse: [default_info_string: 1]], {:error, [:parse], :default_info_string}},
    {[render: [width: -1]], {:error, [:render], :width}},
    {[render: [width: nil]], {:error, [:render], :width}},
    {[render: [ol_width: 18_446_744_073_709_551_616]], {:error, [:render], :ol_width}},
    {[render: [list_style: :x]], {:error, [:render], :list_style}},
    {[render: [alert_style: nil]], {:error, [:render], :alert_style}},
    {[budget: 1000], {:error, [], :budget}},
    {[budget: [parse_time: -1]], {:error, [:budget], :parse_time}}
  ]

  for {options, expected} <- @contract.cases do
    @options options
    @expected expected

    test "MDExNative.validate_options(#{inspect(options)}) returns #{inspect(expected)} as cases in priv/options.exs lists" do
      result =
        case MDExNative.validate_options(@options) do
          {:ok, %MDEx.Options{}} ->
            :ok

          {:error, %NimbleOptions.ValidationError{keys_path: keys_path, key: key}} ->
            {:error, keys_path, key}
        end

      assert result == @expected
    end
  end

  for {options, expected} <- @cases_0_4_0 do
    @options options
    @expected expected

    test "MDExNative.Options.validate(#{inspect(options)}) keeps its 0.4.0 result #{inspect(expected)}" do
      result =
        case Options.validate(@options) do
          {:ok, %Options{}} ->
            :ok

          {:error, %NimbleOptions.ValidationError{keys_path: keys_path, key: key}} ->
            {:error, keys_path, key}
        end

      assert result == @expected
    end
  end

  @struct_markdown "# T\n\n| a | b |\n|-|-|\n| ~~c~~ | www.d.e |\n\n- [x] f\n\n```elixir\ng\n```\n"

  @struct_option_sets [
    {"no options", []},
    {"GFM extensions with unsafe sourcepos rendering",
     [
       extension: [table: true, strikethrough: true, autolink: true, tasklist: true],
       render: [unsafe: true, sourcepos: true]
     ]},
    {"a map of extension, parse and render options",
     %{
       extension: %{header_id_prefix: "h-"},
       parse: %{smart: true},
       render: %{list_style: :star, width: 20}
     }},
    {"table, no sanitizer, Lumis and zero parse_time",
     [
       extension: [table: true],
       sanitize: false,
       syntax_highlight: [engine: :lumis],
       budget: [parse_time: 0]
     ]}
  ]

  for {name, options} <- @struct_option_sets do
    @options options

    test "parse_document returns the same result for a struct as for the options it was built from with #{name}" do
      markdown = @struct_markdown
      options = @options
      struct = Options.validate!(options)

      assert {:parse_document, options, MDExNative.Comrak.parse_document(markdown, struct)} ==
               {:parse_document, options, MDExNative.Comrak.parse_document(markdown, options)}
    end

    test "markdown_to_html returns the same result for a struct as for the options it was built from with #{name}" do
      markdown = @struct_markdown
      options = @options
      struct = Options.validate!(options)

      assert {:markdown_to_html, options, MDExNative.Comrak.markdown_to_html(markdown, struct)} ==
               {:markdown_to_html, options, MDExNative.Comrak.markdown_to_html(markdown, options)}
    end

    test "markdown_to_xml returns the same result for a struct as for the options it was built from with #{name}" do
      markdown = @struct_markdown
      options = @options
      struct = Options.validate!(options)

      assert {:markdown_to_xml, options, MDExNative.Comrak.markdown_to_xml(markdown, struct)} ==
               {:markdown_to_xml, options, MDExNative.Comrak.markdown_to_xml(markdown, options)}
    end

    test "document_to_html returns the same result for a struct as for the options it was built from with #{name}" do
      options = @options
      struct = Options.validate!(options)
      {:ok, document} = MDExNative.Comrak.parse_document(@struct_markdown, options)

      assert {:document_to_html, options, MDExNative.Comrak.document_to_html(document, struct)} ==
               {:document_to_html, options, MDExNative.Comrak.document_to_html(document, options)}
    end

    test "document_to_xml returns the same result for a struct as for the options it was built from with #{name}" do
      options = @options
      struct = Options.validate!(options)
      {:ok, document} = MDExNative.Comrak.parse_document(@struct_markdown, options)

      assert {:document_to_xml, options, MDExNative.Comrak.document_to_xml(document, struct)} ==
               {:document_to_xml, options, MDExNative.Comrak.document_to_xml(document, options)}
    end

    test "document_to_commonmark returns the same result for a struct as for the options it was built from with #{name}" do
      options = @options
      struct = Options.validate!(options)
      {:ok, document} = MDExNative.Comrak.parse_document(@struct_markdown, options)

      assert {:document_to_commonmark, options,
              MDExNative.Comrak.document_to_commonmark(document, struct)} ==
               {:document_to_commonmark, options,
                MDExNative.Comrak.document_to_commonmark(document, options)}
    end
  end

  for {name, options} <- [
        {"no options", []},
        {"extension and render options",
         [
           extension: [table: true, header_id_prefix: "h-"],
           render: %{list_style: :plus, width: 80}
         ]},
        {"Lumis syntax highlighting",
         [syntax_highlight: [engine: :lumis, formatter: {:html_inline, theme: "dracula"}]]},
        {"Syntect syntax highlighting", [syntax_highlight: %{engine: :syntect}]},
        {"syntax highlighting and the sanitizer turned off",
         [syntax_highlight: false, sanitize: false]},
        {"nil syntax_highlight and sanitize", [syntax_highlight: nil, sanitize: nil]},
        {"sanitize: :default", [sanitize: :default]},
        {"sanitize: :clean", [sanitize: :clean]},
        {"a parse_time budget", [budget: [parse_time: 50]]}
      ] do
    @options options

    test "a MDEx.Options struct of #{name} reaches the NIF as the MDExNative.Options struct of the same options" do
      {:ok, native} = Options.native(MDEx.Options.validate!(@options))

      assert Map.delete(native, :__struct__) == Map.from_struct(Options.validate!(@options))
    end
  end

  for {name, sanitize} <- [
        {"a sanitize keyword list", [rm_tags: ["h1"], add_tags: ["x-y"]]},
        {"a sanitize map", %{link_rel: nil, strip_comments: false}}
      ] do
    @sanitize sanitize

    test "a MDEx.Options struct of #{name} reaches the NIF as the MDExNative.Options struct of it merged over the defaults" do
      validated = MDEx.Options.validate!(sanitize: @sanitize)
      {:ok, native} = Options.native(validated)

      assert Map.delete(native, :__struct__) ==
               Map.from_struct(Options.validate!(sanitize: Map.to_list(validated.sanitize)))
    end
  end

  @traced_options [
    extension: [table: true, header_id_prefix: "h-"],
    render: %{list_style: :plus, width: 80},
    budget: nil,
    sanitize: false
  ]

  for {name, given} <- [
        {"an empty list", :empty_list},
        {"an empty map", :empty_map},
        {"valid options", :options},
        {"a map of every option group", :every_option},
        {"a struct", :struct}
      ] do
    @given given

    test "Options.validate/1 with #{name} never calls NimbleOptions.validate/2" do
      options = @traced_options
      struct = Options.validate!(options)
      every_option = Map.new(@groups, &{&1, Map.fetch!(struct, &1)})

      given =
        Map.fetch!(
          %{
            empty_list: [],
            empty_map: %{},
            options: options,
            every_option: every_option,
            struct: struct
          },
          @given
        )

      tracer = spawn_link(fn -> collect([]) end)

      Code.ensure_loaded!(NimbleOptions)
      assert :erlang.trace_pattern({NimbleOptions, :validate, 2}, true, [:local]) == 1
      :erlang.trace(self(), true, [:call, {:tracer, tracer}])

      try do
        assert {:ok, _validated} = Options.validate(given)

        assert calls(tracer) == []
      after
        :erlang.trace(self(), false, [:call])
        :erlang.trace_pattern({NimbleOptions, :validate, 2}, false, [:local])
      end
    end

    test "markdown_to_html with #{name} never calls NimbleOptions.validate/2" do
      options = @traced_options
      struct = Options.validate!(options)
      every_option = Map.new(@groups, &{&1, Map.fetch!(struct, &1)})

      given =
        Map.fetch!(
          %{
            empty_list: [],
            empty_map: %{},
            options: options,
            every_option: every_option,
            struct: struct
          },
          @given
        )

      tracer = spawn_link(fn -> collect([]) end)

      Code.ensure_loaded!(NimbleOptions)
      assert :erlang.trace_pattern({NimbleOptions, :validate, 2}, true, [:local]) == 1
      :erlang.trace(self(), true, [:call, {:tracer, tracer}])

      try do
        assert {:ok, _html} = MDExNative.Comrak.markdown_to_html("*a*", given)

        assert calls(tracer) == []
      after
        :erlang.trace(self(), false, [:call])
        :erlang.trace_pattern({NimbleOptions, :validate, 2}, false, [:local])
      end
    end
  end

  test "invalid options call NimbleOptions.validate/2 once" do
    tracer = spawn_link(fn -> collect([]) end)

    Code.ensure_loaded!(NimbleOptions)
    assert :erlang.trace_pattern({NimbleOptions, :validate, 2}, true, [:local]) == 1
    :erlang.trace(self(), true, [:call, {:tracer, tracer}])

    try do
      assert {:error, _error} = Options.validate(extension: [table: 1])
      assert calls(tracer) == [{NimbleOptions, :validate, 2}]
    after
      :erlang.trace(self(), false, [:call])
      :erlang.trace_pattern({NimbleOptions, :validate, 2}, false, [:local])
    end
  end

  test "the defaults are comrak's" do
    assert Map.take(Options.validate!([]), @groups) == MDExNative.Native.decoded_options(%{})
  end

  test "the NIF decodes and applies every option" do
    changed =
      Map.new(@groups, fn group ->
        {group,
         Map.new(Map.fetch!(@contract, group), fn {key, spec} ->
           value =
             case spec[:type] do
               :boolean -> not spec[:default]
               :string -> "#{key} {@url}"
               {:enum, atoms} -> List.last(atoms -- [spec[:default]])
               {:integer, _range} -> 7
             end

           {key, value}
         end)}
      end)

    options = struct!(Options, changed)
    assert Map.take(options, @groups) == MDExNative.Native.decoded_options(options)
  end

  property "every function returns the same result for accepted options as for the struct validate!/1 builds" do
    markdown = "# a *b*\n\n| c |\n|-|\n"

    check all(options <- options(true), max_runs: 1_500) do
      with {:ok, struct} <- Options.validate(options) do
        assert {options, MDExNative.Comrak.markdown_to_html(markdown, options)} ==
                 {options, MDExNative.Comrak.markdown_to_html(markdown, struct)}
      end
    end
  end

  test "markdown_to_html returns the validation error of an invalid option" do
    assert {:error, %NimbleOptions.ValidationError{key: :table}} =
             MDExNative.Comrak.markdown_to_html("x", extension: [table: 1])
  end

  test "markdown_to_html! raises the error markdown_to_html returns" do
    {:error, error} = MDExNative.Comrak.markdown_to_html("x", extension: [table: 1])

    assert_raise NimbleOptions.ValidationError, Exception.message(error), fn ->
      MDExNative.Comrak.markdown_to_html!("x", extension: [table: 1])
    end
  end

  test "validate/1 returns an error for an unknown option" do
    assert {:error, _error} = Options.validate(extension: [tabel: true])
  end

  test "validate!/1 raises the error validate/1 returns" do
    {:error, error} = Options.validate(extension: [tabel: true])

    assert_raise NimbleOptions.ValidationError, Exception.message(error), fn ->
      Options.validate!(extension: [tabel: true])
    end
  end

  property "validate/1 returns what NimbleOptions.validate/2 alone returns over schema/0 for keyword lists" do
    check all(options <- options(false), max_runs: 2_000) do
      assert {options, result(Options.validate(options))} == {options, result(nimble(options))}
    end
  end

  property "validate/1 returns what the NimbleOptions fallback returns for maps, nil groups, repeated keys and improper lists" do
    check all(options <- options(true), max_runs: 3_000) do
      assert {options, result(Options.validate(options))} ==
               {options, result(Options.validate_with_schema(options))}
    end
  end

  defp options(shapes?) do
    wrong = member_of([true, nil, "x", <<255>>, -1, 3, 2 ** 64, :dash, :semantic, :zzz, 1.0])
    tail = member_of([nil, :x, %{strikethrough: true}, %{parse: []}, [table: true]])

    shape = fn pairs ->
      unique = map(pairs, &Enum.uniq_by(&1, fn {key, _value} -> key end))

      if shapes? do
        frequency([
          {6, pairs},
          {3, map(pairs, &Map.new/1)},
          {1, bind(pairs, fn pairs -> map(tail, &(pairs ++ &1)) end)}
        ])
      else
        unique
      end
    end

    group = fn group ->
      pairs =
        for {key, spec} <- Map.fetch!(@contract, group) do
          tuple({constant(key), frequency([{7, valid(spec)}, {1, wrong}])})
        end

      pairs =
        list_of(frequency([{20, one_of(pairs)}, {1, tuple({constant(:nope), boolean()})}]),
          max_length: 8
        )

      junk = if shapes?, do: member_of([nil, "x", 1]), else: member_of(["x", 1])

      full =
        if shapes?,
          do: [{4, map(pairs, &Map.merge(Map.fetch!(Options.validate!([]), group), Map.new(&1)))}],
          else: []

      {constant(group), frequency([{20, shape.(pairs)}, {1, junk} | full])}
    end

    sanitize = [
      nil,
      false,
      :default,
      :clean,
      :x,
      {:custom, %{}},
      {:custom, %{a: 1}},
      {:custom, %{"a" => 1}},
      [a: 1],
      "x"
    ]

    sanitize = if shapes?, do: [[{:a, 1} | :x] | sanitize], else: sanitize

    top = [
      {4, group.(:extension)},
      {2, group.(:parse)},
      {4, group.(:render)},
      {1, group.(:budget)},
      {1,
       {constant(:syntax_highlight),
        member_of([
          nil,
          false,
          true,
          [engine: :lumis],
          [engine: :x],
          %{inline_code: true},
          %{"engine" => 1}
        ])}},
      {1, {constant(:sanitize), member_of(sanitize)}},
      {1, {constant(:nope), constant(1)}}
    ]

    top
    |> Enum.map(fn {weight, generator} -> {weight, tuple(generator)} end)
    |> frequency()
    |> list_of(max_length: 4)
    |> shape.()
    |> filter(&(is_list(&1) or is_map(&1)))
  end

  defp valid(spec) do
    case {spec[:type], spec[:default]} do
      {:boolean, _default} ->
        boolean()

      {:string, _default} ->
        one_of([constant(nil), string(:utf8)])

      {{:enum, atoms}, _default} ->
        member_of(atoms)

      {{:integer, first..last//1}, nil} ->
        one_of([constant(nil), integer(first..min(last, 1000)), constant(last)])

      {{:integer, first..last//1}, _default} ->
        one_of([integer(first..min(last, 1000)), constant(last)])
    end
  end

  defp collect(calls) do
    receive do
      {:trace, _pid, :call, {module, function, args}} ->
        collect([{module, function, length(args)} | calls])

      {:calls, from, ref} ->
        send(from, {ref, Enum.reverse(calls)}) && collect([])
    end
  end

  defp calls(tracer) do
    delivered = :erlang.trace_delivered(self())
    assert_receive {:trace_delivered, _pid, ^delivered}
    ref = make_ref()
    send(tracer, {:calls, self(), ref})
    assert_receive {^ref, calls}
    calls
  end

  defp nimble(options) do
    with {:ok, validated} <- NimbleOptions.validate(options, Options.schema()),
         do: {:ok, Options.from_keyword(validated)}
  end

  defp result({:ok, %Options{} = options}), do: {:ok, options}

  defp result(
         {:error,
          %NimbleOptions.ValidationError{keys_path: keys_path, key: key, message: message}}
       ),
       do: {:error, keys_path, key, message}
end
