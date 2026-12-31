defmodule MDExNativeE2E.LumisRegressionTest do
  use ExUnit.Case

  if Application.compile_env(:mdex_native, :syntax_highlighter) == :lumis do
    @multi_themes {:html_multi_themes,
                   themes: [light: "catppuccin_latte", dark: "catppuccin_mocha"],
                   default_theme: "light-dark()"}

    test "a time budget returns the whole fence escaped and marks every HTML formatter" do
      line = "let value = a < b && c > d;"
      source = "fn main() {\n" <> String.duplicate(line <> "\n", 4_000) <> "}"

      for formatter <- [
            :html_linked,
            {:html_inline, theme: "onedark"},
            {:html_multi_themes, themes: [dark: "onedark"], default_theme: "dark"}
          ] do
        html = render("```rust\n#{source}\n```", formatter: formatter, budget: [time_limit: 1])

        assert html =~ ~s(data-lumis-budget="time")
        assert length(Regex.scan(~r/let value = a &lt; b &amp;&amp; c &gt; d;/, html)) == 4_000
        assert length(Regex.scan(~r/<span\b/, html)) == 4_002
        refute html =~ "a < b"
      end
    end

    test "a match budget preserves highlighting and reports dropped matches" do
      source = "fn main() { let value = (1 + (2 * (3 - 4))); }"

      html =
        render("```rust\n#{source}\n```",
          formatter: :html_linked,
          budget: [time_limit: 0, match_limit: 1]
        )

      assert html =~ ~s(data-lumis-budget="matches")
      assert length(Regex.scan(~r/<span\b/, html)) > 1
      assert html |> String.replace(~r/<[^>]*>/, "") |> String.trim() == source
    end

    test "omitted and nil limits use defaults, and zero disables the time limit" do
      for budget <- [[], [time_limit: nil, match_limit: nil], [time_limit: 0]] do
        html = render("```rust\nfn main() {}\n```", formatter: :html_linked, budget: budget)

        refute html =~ "data-lumis-budget"
        assert html =~ ~s(class="l-keyword-function")
      end
    end

    test "multi-theme options reach the pre attributes (issue #32)" do
      html = render("```elixir\nIO.puts(:hello)\n```", formatter: @multi_themes)

      assert html =~
               "style=\"color: #4c4f69; color: light-dark(#4c4f69, #cdd6f4); background-color: #eff1f5; background-color: light-dark(#eff1f5, #1e1e2e);\""

      assert Enum.sort(pre_classes(html)) ==
               Enum.sort(["lumis", "lumis-themes", "catppuccin_latte", "catppuccin_mocha"])
    end

    test "a style property filter keeps the multi-theme CSS variables" do
      markdown = "```elixir\n:ok\n```\n<span style=\"--other-dark:red; position:fixed\">x</span>"

      html =
        MDExNative.Comrak.markdown_to_html!(markdown,
          render: [unsafe: true],
          syntax_highlight: [
            engine: :lumis,
            opts: [
              formatter:
                {:html_multi_themes,
                 themes: [dark: "onedark", "my theme.v1": "catppuccin_latte"],
                 css_variable_prefix: "--custom"}
            ]
          ],
          sanitize: [add_generic_attributes: ["style"], filter_style_properties: ["color"]]
        )

      assert html =~ "--custom-dark:"
      assert html =~ "--custom-dark-bg:"
      assert html =~ "--custom-my-theme-v1:"
      assert html =~ ~s(<span style="">x</span>)
    end

    test "a highlighted line sets the background variable of each theme" do
      assert highlighted_line_style(css_variable_prefix: "--code") ==
               "--code-dark-bg:#3b4252; --code-light-bg:#e7eaf0;"
    end

    test "a highlighted line has the background of the default theme's appearance" do
      assert highlighted_line_style(default_theme: "light") ==
               "background-color: #e7eaf0; --lumis-dark-bg:#3b4252;"
    end

    test "a highlighted line has a light-dark() background with that default theme" do
      assert highlighted_line_style(default_theme: "light-dark()") ==
               "background-color: #e7eaf0; background-color: light-dark(#e7eaf0, #3b4252);"
    end

    test "a highlighted line keeps the style the formatter sets with several themes" do
      assert highlighted_line_style(highlight_lines: %{lines: [1], style: "color: red;"}) ==
               "color: red;"
    end

    test "word_diff marks changed words only when enabled" do
      source = "@@ -1 +1 @@\n-x = foo(1)\n+x = foo(2)"
      markdown = "```diff\n#{source}\n```"
      plain = render(markdown, formatter: :html_linked)
      decorated = render(markdown, formatter: :html_linked, word_diff: true)

      refute plain =~ "l-diff-minus-word"
      refute plain =~ "l-diff-plus-word"
      assert decorated =~ ~s(class="l-diff-minus-word")
      assert decorated =~ ~s(class="l-diff-plus-word")
      assert decorated |> String.replace(~r/<[^>]*>/, "") |> String.trim() == source
      assert render(markdown, formatter: :html_linked, word_diff: false) == plain
    end

    test "a diff line keeps its scope around the marker and the injected tokens (issue #128)" do
      source = """
      diff --git a/a.exs b/a.exs
      --- a/a.exs
      +++ b/a.exs
      @@ -1 +1 @@
      -IO.puts("old")
      +IO.puts("new")\
      """

      lines = "```diff\n#{source}\n```" |> render(formatter: :html_linked) |> String.split("\n")

      for {number, marker, scope} <- [{5, "-", "l-diff-minus"}, {6, "+", "l-diff-plus"}] do
        line = Enum.find(lines, &(&1 =~ ~s(data-line="#{number}")))

        assert line |> String.replace(~r/<[^>]*>/, "") |> String.starts_with?(marker)
        assert line =~ ~s(class="l-module">IO</span>)
        assert text_outside(line, scope) == ""
      end
    end

    test "a declared parser highlights, an undeclared one renders plain" do
      declared = highlight("```elixir\nIO.puts(:hello)\n```")
      assert declared =~ "language-elixir"
      # Scoped per token, so the source is split across spans rather than literal.
      assert declared =~ "<span style=\"color: #"

      # `zig` is a language Lumis knows and this project does not depend on.
      # Not fetched, and not an error either: one undeclared fence costs
      # itself, not the document around it.
      undeclared = highlight("```zig\nconst x = 1;\n```")
      assert undeclared =~ "const x = 1;"
      refute undeclared =~ "<span style=\"color: #"
    end

    @tag :tmp_dir
    test "a broken highlight query falls back per fence through both HTML APIs", %{
      tmp_dir: tmp_dir
    } do
      # Use an installed grammar with an invalid query, rather than depending
      # on a particular upstream parser bug remaining unfixed (issue #113).
      parsers = Path.join(tmp_dir, "parsers")
      File.cp_r!(Application.app_dir(:lumis_wasm_rust, "priv/parsers"), parsers)
      manifest = Path.join(parsers, "rust.lumis.json")

      package =
        manifest
        |> File.read!()
        |> Jason.decode!()
        |> put_in(["languages", "rust", "highlights"], "(mdex_invalid_node) @keyword")

      File.write!(manifest, Jason.encode!(package))

      # A fresh VM isolates the broken parser from the suite's runtime/cache.
      run_before_start("""
      import ExUnit.Assertions
      {:ok, _} = Application.ensure_all_started(:mdex_native)
      assert MDExNative.Native.configure_lumis_store(
        #{inspect(Path.join(tmp_dir, "data"))},
        [#{inspect(parsers)}, Application.app_dir(:lumis_wasm_elixir, "priv/parsers")]
      )

      markdown = "Before\\n\\n```rust\\nlet x = a < b && c > d;\\n```\\n\\n```elixir\\nIO.puts(:ok)\\n```\\n\\nAfter"
      document = MDExNative.Comrak.parse_document!(markdown)

      for formatter <- [
            :html_linked,
            {:html_inline, theme: "onedark"},
            {:html_multi_themes, themes: [dark: "onedark"], default_theme: "dark"}
          ] do
        options = [syntax_highlight: [engine: :lumis, opts: [formatter: formatter]]]
        html = MDExNative.Comrak.markdown_to_html!(markdown, options)
        assert MDExNative.Comrak.document_to_html!(document, options) == html
        assert html =~ "<p>Before</p>"
        assert html =~ "<p>After</p>"
        assert html =~ "let x = a &lt; b &amp;&amp; c &gt; d;"
        refute html =~ "a < b"
        refute html =~ "data-lumis-budget"
        assert length(Regex.scan(~r/<pre\\b/, html)) == 2
        assert length(Regex.scan(~r/<\\/code><\\/pre>/, html)) == 2

        # A later, healthy fence must still receive syntax highlighting.
        assert html =~ "language-elixir"
        refute html =~ "IO.puts(:ok)"
      end
      """)
    end

    test "a fence rendered at compile time is highlighted" do
      assert MDExNativeE2E.CompileTimeRender.from_keyword() =~ "<span style=\"color: #"
    end

    test "legacy formatter attributes do not require existing atoms" do
      name = "data-custom-#{System.unique_integer([:positive])}"
      assert_raise ArgumentError, fn -> String.to_existing_atom(name) end

      wire = %{
        formatter:
          {:html_inline,
           %{
             theme: {:string, "onedark"},
             pre_attrs: [{name, "pre-value"}],
             code_attrs: [{name, "code-value"}]
           }}
      }

      for syntax_highlight <- [[engine: :lumis, opts: wire], %{engine: :lumis, opts: wire}] do
        html =
          MDExNative.Comrak.markdown_to_html!("```elixir\n:ok\n```",
            render: [unsafe: true],
            syntax_highlight: syntax_highlight
          )

        assert html =~ ~r/<pre\b[^>]*#{name}="pre-value"/
        assert html =~ ~r/<code\b[^>]*#{name}="code-value"/
      end

      assert_raise ArgumentError, fn -> String.to_existing_atom(name) end
    end

    test "every option Lumis.highlight/2 takes is accepted" do
      # Deprecated, but it still themes the fence, as it did through Lumis.
      assert render("```elixir\n:ok\n```", theme: "dracula") =~ "background-color: #282a36"

      # A fence decides its own language and has nothing to annotate.
      assert render("```elixir\n:ok\n```",
               language: "rust",
               annotations: [],
               budget: [time_limit: 1000],
               rainbow_brackets: true
             ) =~ "language-elixir"
    end

    test "an invalid Lumis option raises ArgumentError naming it" do
      error =
        assert_raise ArgumentError, fn ->
          render("```elixir\n:ok\n```", formatter: {:html_inline, them: "dracula"})
        end

      # Where the option sat is this library's; the rest is lumis-core's, and
      # its list of valid options grows with Lumis.
      assert error.message =~
               ~r/^invalid value for :syntax_highlight option: invalid value for :opts option: /

      assert error.message =~ "unknown option :them (did you mean :theme?)"
    end

    test "compiled parsers go where :lumis keeps its own, or in this application without it" do
      expected =
        case :code.priv_dir(:lumis) do
          {:error, :bad_name} -> :code.priv_dir(:mdex_native)
          priv -> priv
        end

      assert MDExNative.Application.data_dir() == Path.join(List.to_string(expected), "lumis")
    end

    if System.fetch_env!("MDEX_NATIVE_E2E_CASE") == "lumis" do
      # MDEx 0.14.1 and projects that copied it convert options with Lumis
      # 0.10's `Lumis.rust_options!/1` before calling mdex_native.
      test "legacy wire options and caller options render identically through both HTML APIs" do
        markdown = "```elixir\n" <> Enum.map_join(1..7, "\n", &"IO.puts(#{&1})") <> "\n```"
        document = MDExNative.Comrak.parse_document!(markdown)

        cases = [
          {[
             formatter:
               {:html_inline,
                theme: "dracula",
                pre_attrs: ["data-legacy": "pre"],
                code_attrs: ["data-legacy": "code"],
                header: %{open_tag: "<section data-legacy=\"header\">", close_tag: "</section>"},
                highlight_lines: %{
                  lines: [1, 3..7//2],
                  style: "background-color: #123456;",
                  class: "selected"
                }}
           ],
           [
             "#282a36",
             "data-legacy=\"pre\"",
             "data-legacy=\"code\"",
             "background-color: #123456;"
           ], [1, 3, 5, 7]},
          {[
             formatter:
               {:html_inline,
                theme: Lumis.Theme.get("dracula"),
                highlight_lines: %{lines: [2], style: :theme, class: "selected"}}
           ], ["#282a36", "background-color: #44475a;"], [2]},
          {[
             formatter: {:html_linked, highlight_lines: %{lines: [2..6//2], class: "selected"}}
           ], ["l-punctuation"], [2, 4, 6]},
          {[formatter: @multi_themes],
           ["light-dark(#4c4f69, #cdd6f4)", "catppuccin_latte", "catppuccin_mocha"], []},
          # Non-HTML formatters retain the existing HTML fallback for a fence.
          {[formatter: {:terminal, theme: "dracula", background: "#abcdef", width: 80}],
           ["<pre", "#282a36"], []},
          {[formatter: {:terminal, theme: "dracula", background: :theme}], ["<pre", "#282a36"],
           []},
          {[formatter: {:bbcode_scoped, highlight_lines: %{lines: [2]}}], ["<pre", "<code"], []}
        ]

        for {opts, fragments, selected_lines} <- cases do
          wire = opts |> Lumis.validate_options!() |> Lumis.rust_options!()
          expected = render(markdown, opts)

          for fragment <- fragments, do: assert(expected =~ fragment)

          # A header wraps the whole fence, closing after Comrak's `</pre>`.
          {_formatter, formatter_opts} = opts[:formatter]

          if formatter_opts[:header] do
            assert expected =~
                     ~r{\A<section data-legacy="header"><pre[^>]*>.*</code></pre>\n</section>\n\z}s
          else
            refute expected =~ "<section"
          end

          for line <- 1..7 do
            selected? =
              Regex.match?(
                ~r/<span\b(?=[^>]*class="[^"]*\bselected\b)(?=[^>]*data-line="#{line}")[^>]*>/,
                expected
              )

            assert selected? == line in selected_lines
          end

          for syntax_highlight <- [
                [engine: :lumis, opts: opts],
                %{engine: :lumis, opts: opts},
                %{engine: :lumis, opts: Map.new(opts)},
                [opts: opts],
                opts,
                Map.new(opts),
                [engine: :lumis, opts: wire],
                %{engine: :lumis, opts: wire},
                [opts: wire],
                wire
              ] do
            options = [render: [unsafe: true], syntax_highlight: syntax_highlight]

            assert MDExNative.Comrak.markdown_to_html!(markdown, options) == expected,
                   "markdown_to_html/2 diverged for #{inspect(syntax_highlight)}"

            assert MDExNative.Comrak.document_to_html!(document, options) == expected,
                   "document_to_html/2 diverged for #{inspect(syntax_highlight)}"
          end
        end

        assert MDExNativeE2E.CompileTimeRender.from_map() ==
                 MDExNativeE2E.CompileTimeRender.from_keyword()
      end

      # MDEx publishes flat spans where Lumis nests them, so a fence and
      # Lumis.highlight/2 agree on colour but not on element structure. These are
      # the languages whose scopes never nest, where the two must match exactly.
      @parity_samples [
        {"html", "<div class=\"a\"><script>let x = 1;</script></div>"},
        {"rust", "fn main() {\n    let v: Vec<String> = vec![];\n}"},
        {"json", "{\"a\": [1, 2, {\"b\": null}]}"}
      ]

      test "a fence renders exactly what Lumis.highlight would" do
        {name, formatter_opts} = formatter = {:html_inline, theme: "onedark"}

        for {language, source} <- @parity_samples do
          direct =
            Lumis.highlight!(source, formatter: {name, [language: language] ++ formatter_opts})

          rendered =
            "```#{language}\n#{source}\n```"
            |> render(formatter: formatter)
            |> String.trim_trailing("\n")

          assert direct == rendered, "#{language} diverged from Lumis.highlight/2"
        end
      end

      test "the parsers mdex_native reads are the ones Lumis resolves" do
        assert Lumis.Packages.installed_dirs() != []
      end
    end

    # Compiled modules go under the Lumis data directory, where `:lumis` keeps
    # its own, so a parser is compiled once rather than once per NIF.
    @tag :tmp_dir
    test "modules this NIF compiles go under the Lumis data directory", %{tmp_dir: tmp_dir} do
      compiled = Path.join([tmp_dir, "data", "compiled"])

      output =
        run_before_start("""
        Application.put_env(:lumis, :data_dir, #{inspect(Path.join(tmp_dir, "data"))})
        {:ok, _} = Application.ensure_all_started(:mdex_native)
        MDExNative.Comrak.markdown_to_html!("```elixir\\nIO.puts(:hello)\\n```", syntax_highlight: [engine: :lumis])
        IO.write("compiled_in_data_dir=" <> inspect(File.dir?(#{inspect(compiled)})))
        """)

      assert output =~ "compiled_in_data_dir=true"
    end

    # A render with no fence configures the store without building it, and
    # `config/runtime.exs` runs after compilation, before :mdex_native starts.
    # The directory it sets still has to reach the store.
    @tag :tmp_dir
    test "config set after a render that built no store applies when :mdex_native starts", %{
      tmp_dir: tmp_dir
    } do
      compiled = Path.join([tmp_dir, "data", "compiled"])

      output =
        run_before_start("""
        MDExNative.Comrak.parse_document!("# Hello")
        Application.put_env(:lumis, :data_dir, #{inspect(Path.join(tmp_dir, "data"))})
        {:ok, _} = Application.ensure_all_started(:mdex_native)
        MDExNative.Comrak.markdown_to_html!("```elixir\\nIO.puts(:hello)\\n```", syntax_highlight: [engine: :lumis])
        IO.write("compiled_in_data_dir=" <> inspect(File.dir?(#{inspect(compiled)})))
        """)

      assert output =~ "compiled_in_data_dir=true"
    end

    # The store and its engine are built once per VM, and this suite's VM built
    # them already, so each of these needs a VM of its own.
    defp run_before_start(script) do
      {output, status} =
        System.cmd("mix", ["run", "--no-start", "--no-compile", "-e", script],
          env: [{"MIX_ENV", "test"}],
          stderr_to_stdout: true
        )

      assert status == 0, output
      output
    end

    defp highlight(markdown) do
      MDExNative.Comrak.markdown_to_html!(markdown, syntax_highlight: [engine: :lumis])
    end

    defp render(markdown, opts) do
      MDExNative.Comrak.markdown_to_html!(markdown,
        render: [unsafe: true],
        syntax_highlight: [engine: :lumis, opts: opts]
      )
    end

    defp highlighted_line_style(options) do
      themes = [light: "catppuccin_latte", dark: "catppuccin_mocha"]
      options = Keyword.merge([themes: themes, highlight_lines: %{lines: [1]}], options)
      html = render("```elixir\n:ok\n```", formatter: {:html_multi_themes, options})
      [_, style] = Regex.run(~r/class="l-line" style="[^"]*vertical-align: top; ([^"]*)"/, html)
      style
    end

    # The text in a rendered line that no span with `class` encloses.
    defp text_outside(line, class) do
      ~r/<span[^>]*class="([^"]*)"[^>]*>|<[^>]*>|[^<]+/
      |> Regex.scan(line)
      |> Enum.reduce({[], ""}, fn
        ["</span>"], {[_ | open], outside} -> {open, outside}
        [_tag, classes], {open, outside} -> {[classes | open], outside}
        ["<" <> _other_tag], acc -> acc
        [text], {open, outside} -> {open, if(class in open, do: outside, else: outside <> text)}
      end)
      |> elem(1)
    end
  end

  defp pre_classes(html) do
    [_before, pre] = String.split(html, "<pre class=\"", parts: 2)
    [classes | _after] = String.split(pre, "\"", parts: 2)

    String.split(classes, " ")
  end
end
