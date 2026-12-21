defmodule MDExNativeTest do
  use ExUnit.Case
  use ExUnitProperties

  alias MDEx.Attributes
  alias MDEx.BlockId
  alias MDEx.BlockQuote
  alias MDEx.Callout
  alias MDEx.CalloutTitle
  alias MDEx.Code
  alias MDEx.CodeBlock
  alias MDEx.CommentInline
  alias MDEx.Escaped
  alias MDEx.EscapedTag
  alias MDEx.GridTable
  alias MDEx.GridTableCell
  alias MDEx.GridTableColumn
  alias MDEx.GridTableRow
  alias MDEx.Heading
  alias MDEx.Image
  alias MDEx.Link
  alias MDEx.LinkReferenceDefinition
  alias MDEx.ListItem
  alias MDEx.MathBlock
  alias MDEx.MultilineComment
  alias MDEx.Paragraph
  alias MDEx.Text
  alias MDEx.WikiLink

  @code_block_markdown """
  ```elixir
  IO.puts("Hello")
  ```
  """

  doctest MDExNative

  test "anchorizes text" do
    assert MDExNative.anchorize("Hello World") == "hello-world"
  end

  test "dangerous_url?" do
    assert MDExNative.dangerous_url?("javascript:malicious")
    assert MDExNative.dangerous_url?("Javascript:malicious")
    assert MDExNative.dangerous_url?("data:malicious")
    assert MDExNative.dangerous_url?("Data:malicious")
    assert MDExNative.dangerous_url?("vbscript:malicious")
    assert MDExNative.dangerous_url?("FILE:malicious")

    refute MDExNative.dangerous_url?("data:image/png/x")
    refute MDExNative.dangerous_url?("data:image/gif/x")
    refute MDExNative.dangerous_url?("data:image/jpeg/x")
    refute MDExNative.dangerous_url?("data:image/webp/x")
    refute MDExNative.dangerous_url?("https://elixir-lang.org")
  end

  test "anchorize drops the invalid bytes of a heading" do
    assert MDExNative.anchorize("a" <> <<255>> <> "b c") == "ab-c"
  end

  test "anchorize returns -1 for a heading of only invalid bytes" do
    assert MDExNative.anchorize(<<255>>) == "-1"
  end

  test "dangerous_url? is true for a javascript: URL with invalid UTF-8 after the scheme" do
    assert MDExNative.dangerous_url?("javascript:" <> <<255>>)
  end

  test "dangerous_url? is false for a lone invalid UTF-8 byte" do
    refute MDExNative.dangerous_url?(<<255>>)
  end

  test "dangerous_url? is false for an invalid UTF-8 byte before a dangerous scheme" do
    refute MDExNative.dangerous_url?(<<255>> <> "data:text/html")
  end

  test "renders markdown with Comrak options" do
    html = MDExNative.to_html!("- [x] done", extension: [tasklist: true])

    assert html =~ ~s(<input type="checkbox" checked="" disabled="" /> done)
  end

  describe "Obsidian comments" do
    @options [extension: [ofm_comments: true]]

    test "preserves inline and block comments across AST conversion but omits them from HTML" do
      markdown = "a %%inline <secret>%% b\n\n%%\nblock **secret**\n%%\n"
      document = MDExNative.parse_document!(markdown, @options)

      assert %{
               nodes: [
                 %Paragraph{
                   nodes: [
                     %Text{literal: "a "},
                     %CommentInline{literal: "inline <secret>", sourcepos: sourcepos},
                     %Text{literal: " b"}
                   ]
                 },
                 %MultilineComment{literal: "\nblock **secret**\n", closed: true}
               ]
             } = document

      assert sourcepos.start == {1, 3}
      assert sourcepos.end == {1, 21}
      assert MDExNative.to_html!(markdown, @options) == "<p>a  b</p>"
      assert MDExNative.to_html!(document, @options) == "<p>a  b</p>"
      assert MDExNative.to_markdown!(document, @options) == String.trim_trailing(markdown, "\n")

      xml = MDExNative.to_xml!(markdown, @options)
      assert xml =~ ~s(<comment xml:space="preserve">inline &lt;secret&gt;</comment>)
      assert xml =~ "block **secret**"
      assert MDExNative.to_xml!(document, @options) == xml
    end

    test "preserves unclosed block comments without adding a closing delimiter" do
      markdown = "%%\nunfinished"
      document = MDExNative.parse_document!(markdown, @options)

      assert %{nodes: [%MultilineComment{closed: false, literal: "\nunfinished"}]} =
               document

      assert MDExNative.to_markdown!(document, @options) == markdown
      assert MDExNative.to_html!(document, @options) == ""
    end

    test "is opt-in and leaves comment syntax in code alone" do
      assert MDExNative.to_html!("a %%hidden%% b") == "<p>a %%hidden%% b</p>"

      assert MDExNative.to_html!("a %%hidden%% b",
               extension: [ofm_comments: false]
             ) ==
               "<p>a %%hidden%% b</p>"

      assert MDExNative.to_html!("`%%inline%%`\n\n```\n%%block%%\n```", @options) ==
               "<p><code>%%inline%%</code></p>\n<pre><code>%%block%%\n</code></pre>"
    end
  end

  describe "Obsidian callouts" do
    @options [extension: [ofm_callouts: true]]

    test "round-trips metadata, Markdown titles, nested body nodes, and all fold states" do
      for {marker, fold} <- [{"", :none}, {"+", :expanded}, {"-", :collapsed}] do
        markdown = "> [!My Type|a&b]#{marker} **Title**\n> Body\n>\n> - item\n"
        document = MDExNative.parse_document!(markdown, @options)

        assert %{
                 nodes: [
                   %Callout{
                     callout_type: "my-type",
                     metadata: "a&b",
                     fold: ^fold,
                     nodes: [
                       %CalloutTitle{
                         nodes: [
                           %Paragraph{
                             nodes: [%MDEx.Strong{nodes: [%Text{literal: "Title"}]}]
                           }
                         ]
                       },
                       %Paragraph{nodes: [%Text{literal: "Body"}]},
                       %MDEx.List{}
                     ],
                     sourcepos: %{start: {1, 1}, end: {4, 8}}
                   }
                 ]
               } = document

        html =
          ~s(<div class="callout" data-callout="my-type" data-callout-metadata="a&amp;b" data-callout-fold="#{fold}">\n) <>
            "<div class=\"callout-title\">\n<strong>Title</strong>\n</div>\n" <>
            "<div class=\"callout-content\">\n<p>Body</p>\n<ul>\n<li>item</li>\n</ul>\n</div>\n</div>"

        assert MDExNative.to_html!(markdown, @options) == html
        assert MDExNative.to_html!(document, @options) == html

        xml = MDExNative.to_xml!(markdown, @options)
        assert xml =~ ~s(<callout type="my-type" metadata="a&amp;b" fold="#{fold}">)
        assert xml =~ "<callout_title>"
        assert MDExNative.to_xml!(document, @options) == xml

        commonmark = MDExNative.to_markdown!(document, @options)
        assert commonmark =~ "> [!my-type|a&b]#{marker} **Title**"
        assert MDExNative.to_html!(commonmark, @options) == html
      end
    end

    test "defaults, opt-in behavior, and precedence over alerts" do
      markdown = "> [!note]\n> Body"

      assert %{nodes: [%MDEx.BlockQuote{}]} =
               MDExNative.parse_document!(markdown)

      assert %{nodes: [%Callout{metadata: nil, fold: :none, nodes: [%Paragraph{}]}]} =
               MDExNative.parse_document!(markdown, @options)

      html = MDExNative.to_html!(markdown, @options)
      assert html =~ ~s(<div class="callout-title">Note</div>)

      both = [extension: [ofm_callouts: true, alerts: true]]
      assert MDExNative.to_html!(markdown, both) == html

      assert %{nodes: [%MDEx.Alert{title: "Title"}]} =
               MDExNative.parse_document!("> [!note]Title\n> Body", both)
    end
  end

  describe "Obsidian block IDs" do
    @options [extension: [ofm_block_ids: true]]

    test "label the block they end and round-trip through the AST" do
      markdown = "Some paragraph ^abc-1\n\n- item ^Up\n"
      document = MDExNative.parse_document!(markdown, @options)

      assert %{
               nodes: [
                 %Paragraph{
                   nodes: [
                     %Text{literal: "Some paragraph "},
                     %BlockId{name: "abc-1", sourcepos: %{start: {1, 16}, end: {1, 21}}}
                   ]
                 },
                 %MDEx.List{
                   nodes: [
                     %MDEx.ListItem{
                       nodes: [%Paragraph{nodes: [_, %BlockId{name: "Up"}]}]
                     }
                   ]
                 }
               ]
             } = document

      html = ~s(<p id="^abc-1">Some paragraph </p>\n<ul>\n<li id="^Up">item </li>\n</ul>)
      assert MDExNative.to_html!(markdown, @options) == html
      assert MDExNative.to_html!(document, @options) == html
      assert MDExNative.to_markdown!(document, @options) == String.trim_trailing(markdown, "\n")

      assert MDExNative.to_xml!(document, @options) =~
               ~s(<block_id name="abc-1" />)

      assert MDExNative.to_html!(markdown) ==
               "<p>Some paragraph ^abc-1</p>\n<ul>\n<li>item ^Up</li>\n</ul>"
    end
  end

  describe "grid tables" do
    @options [extension: [grid_table: true]]

    @grid_table """
    +---+------+
    | a | b    |
    +:==+=====:+
    | c | d    |
    +---+ d    +
    | e | d    |
    +===+======+
    | f        |
    +===+======+
    """

    test "parse sections, spans, and column alignment and width" do
      assert %{
               nodes: [
                 %GridTable{
                   columns: [
                     %GridTableColumn{alignment: :left, width: 3},
                     %GridTableColumn{alignment: :right, width: 6}
                   ],
                   nodes: [
                     %GridTableRow{
                       section: :head,
                       nodes: [%GridTableCell{column: 0}, %GridTableCell{column: 1}]
                     },
                     %GridTableRow{
                       section: :body,
                       nodes: [
                         %GridTableCell{column: 0, colspan: 1, rowspan: 1},
                         %GridTableCell{
                           column: 1,
                           colspan: 1,
                           rowspan: 2,
                           nodes: [%Paragraph{nodes: [%Text{literal: "d"} | _]}]
                         }
                       ]
                     },
                     %GridTableRow{section: :body, nodes: [%GridTableCell{column: 0}]},
                     %GridTableRow{
                       section: :foot,
                       nodes: [%GridTableCell{column: 0, colspan: 2, rowspan: 1}]
                     }
                   ]
                 }
               ]
             } = MDExNative.parse_document!(@grid_table, @options)
    end

    test "render to HTML from Markdown and from the AST, and back to CommonMark" do
      document = MDExNative.parse_document!(@grid_table, @options)
      html = MDExNative.to_html!(@grid_table, @options)

      assert html =~
               ~s(<thead>\n<tr>\n<th align="left">a</th>\n<th align="right">b</th>\n</tr>\n</thead>)

      assert html =~ ~s(<td rowspan="2" align="right">d\nd\nd</td>)
      assert html =~ ~s(<tfoot>\n<tr>\n<td colspan="2" align="left">f</td>\n</tr>\n</tfoot>)
      refute html =~ "<colgroup>"

      assert MDExNative.to_html!(document, @options) == html

      commonmark = MDExNative.to_markdown!(document, @options)
      assert MDExNative.to_html!(commonmark, @options) == html

      assert MDExNative.to_html!(@grid_table,
               extension: [grid_table: true],
               render: [grid_table_widths: true]
             ) =~
               ~s(<colgroup>\n<col style="width:33.33%" />\n<col style="width:66.67%" />\n</colgroup>)
    end

    test "writes column widths in the grid_table_width_unit" do
      render = fn render ->
        MDExNative.to_html!(@grid_table,
          extension: [grid_table: true],
          render: render
        )
      end

      assert render.(grid_table_widths: true, grid_table_width_unit: :ch) =~
               ~s(<colgroup>\n<col style="width:3ch" />\n<col style="width:6ch" />\n</colgroup>)

      assert render.(grid_table_widths: true, grid_table_width_unit: :percent) ==
               render.(grid_table_widths: true)

      refute render.(grid_table_width_unit: :ch) =~ "<colgroup>"
    end

    test "is opt-in" do
      assert MDExNative.to_html!(@grid_table) =~ "<p>+---+------+\n"
    end
  end

  describe "link reference definitions" do
    @markdown "[Foo  Bar]: https://x.com \"T\"\n\n[foo bar]\n"

    test "are consumed by default" do
      assert %{nodes: [%Paragraph{}]} = MDExNative.parse_document!(@markdown)
    end

    test "stay in the AST with leave_link_reference_definitions and round-trip" do
      options = [parse: [leave_link_reference_definitions: true]]
      document = MDExNative.parse_document!(@markdown, options)

      assert %{
               nodes: [
                 %LinkReferenceDefinition{
                   label: "Foo Bar",
                   url: "https://x.com",
                   title: "T",
                   sourcepos: %{start: {1, 1}, end: {1, 29}}
                 },
                 %Paragraph{}
               ]
             } = document

      assert MDExNative.to_html!(document, options) ==
               ~s(<p><a href="https://x.com" title="T">foo bar</a></p>)

      assert MDExNative.to_markdown!(document, options) ==
               ~s{[Foo Bar]: https://x.com "T"\n\n[foo bar](https://x.com "T")}
    end

    test "stay in block quotes and list items with the label as written" do
      markdown = "> [a\\]b]: /u 'q\"t'\n\n- [c]: /v\n"
      options = [parse: [leave_link_reference_definitions: true]]

      assert %{
               nodes: [
                 %BlockQuote{
                   nodes: [%LinkReferenceDefinition{label: "a\\]b", url: "/u", title: "q\"t"}]
                 },
                 %MDEx.List{
                   nodes: [%ListItem{nodes: [%LinkReferenceDefinition{label: "c"}]}]
                 }
               ]
             } = document = MDExNative.parse_document!(markdown, options)

      assert MDExNative.to_markdown!(document, options) ==
               ~s(> [a\\]b]: /u "q\\"t"\n\n- [c]: /v)
    end

    test "built in Elixir write a normalized label and leave resolved links alone" do
      document = %{
        sourcepos: %MDEx.Sourcepos{},
        nodes: [
          %LinkReferenceDefinition{label: "  Foo\n  Bar ", url: "/new", title: "T"},
          %Paragraph{
            nodes: [%Link{url: "/old", title: "", nodes: [%Text{literal: "foo bar"}]}]
          }
        ]
      }

      assert MDExNative.to_html!(document) ==
               ~s(<p><a href="/old">foo bar</a></p>)

      assert MDExNative.to_markdown!(document) ==
               ~s{[Foo Bar]: /new "T"\n\n[foo bar](/old)}

      assert MDExNative.to_xml!(document) =~
               ~s(<link_reference_definition label="Foo Bar" destination="/new" title="T" />)
    end
  end

  describe "math blocks" do
    @options [extension: [math_dollars: true, math_dollars_block: true]]

    test "parse lines between $$ fences as display math and round-trip through the AST" do
      markdown = "$$\nx = *1*\n\ny\n$$\n"
      document = MDExNative.parse_document!(markdown, @options)

      assert %{
               nodes: [
                 %MathBlock{
                   literal: "x = *1*\n\ny\n",
                   closed: true,
                   fence_offset: 0,
                   sourcepos: %{start: {1, 1}, end: {5, 2}}
                 }
               ]
             } = document

      html = ~s(<div data-math-style="display">\nx = *1*\n\ny\n</div>)
      assert MDExNative.to_html!(markdown, @options) == html
      assert MDExNative.to_html!(document, @options) == html
      assert MDExNative.to_markdown!(document, @options) == String.trim_trailing(markdown, "\n")
    end

    test "run to the end of the document when unclosed" do
      assert %{nodes: [%MathBlock{literal: "x\n", closed: false}]} =
               MDExNative.parse_document!("$$\nx\n", @options)
    end

    test "need math_dollars too" do
      assert %{nodes: [%Paragraph{}]} =
               MDExNative.parse_document!("$$\nx\n$$\n",
                 extension: [math_dollars_block: true]
               )
    end
  end

  test "a nested MDEx.Document renders in place of it, and a nested bare map returns DecodeError" do
    paragraph = %MDEx.Paragraph{nodes: [%MDEx.Text{literal: "inner"}]}
    heading = %MDEx.Heading{level: 1, nodes: [%MDEx.Text{literal: "t"}]}
    nested = %{__struct__: MDEx.Document, nodes: [paragraph], sourcepos: %MDEx.Sourcepos{}}
    document = %{nodes: [heading, nested], sourcepos: %MDEx.Sourcepos{}}
    bare = %{document | nodes: [heading, %{nodes: [paragraph], sourcepos: %MDEx.Sourcepos{}}]}

    assert MDExNative.to_html(document, []) == {:ok, "<h1>t</h1>\n<p>inner</p>"}
    assert MDExNative.to_markdown(document, []) == {:ok, "# t\n\ninner"}

    assert MDExNative.to_xml(document, []) ==
             {:ok,
              "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE document SYSTEM \"CommonMark.dtd\">\n<document xmlns=\"http://commonmark.org/xml/1.0\">\n  <heading level=\"1\">\n    <text xml:space=\"preserve\">t</text>\n  </heading>\n  <document xmlns=\"http://commonmark.org/xml/1.0\">\n    <paragraph>\n      <text xml:space=\"preserve\">inner</text>\n    </paragraph>\n  </document>\n</document>"}

    for function <- [:to_html, :to_xml, :to_markdown] do
      assert {:error, %MDEx.DecodeError{}} = apply(MDExNative, function, [bare, []])
    end
  end

  describe "invalid input" do
    test "returns an error for Markdown that isn't valid UTF-8" do
      for fun <- [:parse_document, :to_html, :to_xml] do
        assert {:error, %MDEx.InvalidInputError{}} =
                 apply(MDExNative, fun, [<<255, ?a>>, []])
      end
    end

    test "returns an error for a document it cannot decode" do
      document = %{
        sourcepos: %MDEx.Sourcepos{},
        nodes: [%Heading{nodes: [%Text{literal: "x"}], level: -1}]
      }

      for fun <- [:to_html, :to_xml, :to_markdown],
          root <- [document, %{nodes: [%Paragraph{nodes: [%Text{literal: "x"}]}]}] do
        assert {:error, %MDEx.DecodeError{}} =
                 apply(MDExNative, fun, [root, []])
      end
    end

    test "renders a node or a non-empty list of nodes as a document that holds them" do
      heading = %Heading{level: 1, nodes: [%Text{literal: "Hi"}]}
      paragraph = %Paragraph{nodes: [%Text{literal: "text"}]}

      for source <- [heading, [heading, paragraph], %Text{literal: "a"}],
          fun <- [:to_html, :to_xml, :to_markdown],
          options <- [[], [render: [sourcepos: true]]] do
        document = %{nodes: List.wrap(source), sourcepos: %MDEx.Sourcepos{}}

        assert apply(MDExNative, fun, [source, options]) ==
                 apply(MDExNative, fun, [document, options])
      end

      assert MDExNative.to_html(heading) == {:ok, "<h1>Hi</h1>"}

      for fun <- [:to_html, :to_xml, :to_markdown] do
        for source <- [[], %URI{}] do
          assert {:error, %MDEx.InvalidInputError{reason: :invalid_type, found: ^source}} =
                   apply(MDExNative, fun, [source, []])
        end

        assert {:error, %MDEx.DecodeError{}} = apply(MDExNative, fun, [%{a: 1}, []])
      end
    end

    test "returns invalid options and a source of the wrong type as errors, which the bang functions raise" do
      {:ok, document} = MDExNative.parse_document("# Hi")

      calls = [
        {:parse_document, [document, []], {:invalid_type, document}},
        {:to_html, [123, []], {:invalid_type, 123}},
        {:to_xml, [nil, []], {:invalid_type, nil}},
        {:to_markdown, ["# Hi", []], {:invalid_type, "# Hi"}},
        {:parse_document, ["# Hi", [extension: [nope: true]]], :options},
        {:to_html, ["# Hi", :x], :options},
        {:to_xml, [123, [render: [unsafe: 1]]], :options},
        {:to_markdown, [document, [nope: true]], :options},
        {:validate_options, [[extension: [nope: true]]], :options}
      ]

      for {fun, args, expected} <- calls do
        result = apply(MDExNative, fun, args)

        case expected do
          {:invalid_type, found} ->
            assert {:error, %MDEx.InvalidInputError{reason: :invalid_type, found: ^found}} =
                     result

          :options ->
            assert {:error, %NimbleOptions.ValidationError{}} = result
        end

        {:error, exception} = result

        assert_raise exception.__struct__, Exception.message(exception), fn ->
          apply(MDExNative, :"#{fun}!", args)
        end
      end
    end
  end

  describe "hand-built documents" do
    @text %MDEx.Text{literal: "x"}
    @cell %MDEx.TableCell{nodes: [@text]}
    @grid_cell %MDEx.GridTableCell{nodes: [%MDEx.Paragraph{nodes: [@text]}]}
    @heading %MDEx.Heading{level: 1, nodes: [@text]}

    test "to_html returns DecodeError for a table cell outside a table row" do
      assert {:error, %MDEx.DecodeError{}} = MDExNative.to_html(@cell)
    end

    test "to_html returns DecodeError for a table row outside a table" do
      assert {:error, %MDEx.DecodeError{}} = MDExNative.to_html(%MDEx.TableRow{nodes: [@cell]})
    end

    test "to_html returns DecodeError for a grid table cell outside a grid table row" do
      assert {:error, %MDEx.DecodeError{}} = MDExNative.to_html(@grid_cell)
    end

    test "to_html returns DecodeError for a grid table cell in a paragraph of a grid table" do
      grid = %MDEx.GridTable{nodes: [%MDEx.Paragraph{nodes: [@grid_cell]}]}

      assert {:error, %MDEx.DecodeError{}} = MDExNative.to_html(grid)
    end

    test "to_xml returns DecodeError for a table cell outside a table row" do
      assert {:error, %MDEx.DecodeError{}} = MDExNative.to_xml(@cell)
    end

    test "to_markdown returns DecodeError for a list item outside a list" do
      item = %MDEx.ListItem{nodes: [%MDEx.Paragraph{nodes: [@text]}]}

      assert {:error, %MDEx.DecodeError{}} = MDExNative.to_markdown(item)
    end

    test "to_markdown returns DecodeError for description details outside a description item" do
      details = %MDEx.DescriptionDetails{nodes: [%MDEx.Paragraph{nodes: [@text]}]}

      assert {:error, %MDEx.DecodeError{}} = MDExNative.to_markdown(details)
    end

    test "to_markdown returns DecodeError for a description item outside a description list" do
      term = %MDEx.DescriptionTerm{nodes: [%MDEx.Paragraph{nodes: [@text]}]}

      assert {:error, %MDEx.DecodeError{}} =
               MDExNative.to_markdown(%MDEx.DescriptionItem{nodes: [term]})
    end

    test "to_html returns DecodeError for an improper list of nodes" do
      assert {:error, %MDEx.DecodeError{}} = MDExNative.to_html([@heading | :x])
    end

    test "to_xml returns DecodeError for a document whose nodes end in an improper list" do
      document = %{nodes: [%MDEx.Paragraph{nodes: [@text | :x]}], sourcepos: %MDEx.Sourcepos{}}

      assert {:error, %MDEx.DecodeError{}} = MDExNative.to_xml(document)
    end

    test "to_markdown returns DecodeError for an improper list of nodes" do
      assert {:error, %MDEx.DecodeError{}} = MDExNative.to_markdown([@heading | :x])
    end

    test "to_markdown renders the text of a list item inside an escaped node" do
      item = %MDEx.ListItem{nodes: [%MDEx.Paragraph{nodes: [%MDEx.Text{literal: "i"}]}]}
      paragraph = %MDEx.Paragraph{nodes: [%MDEx.Escaped{nodes: [item]}]}

      assert MDExNative.to_markdown(paragraph) == {:ok, "i"}
    end

    test "to_markdown renders a list item inside a wikilink as its title" do
      item = %MDEx.ListItem{nodes: [%MDEx.Paragraph{nodes: [%MDEx.Text{literal: "i"}]}]}
      paragraph = %MDEx.Paragraph{nodes: [%MDEx.WikiLink{url: "u", nodes: [item]}]}

      assert MDExNative.to_markdown(paragraph, extension: [wikilinks_title_after_pipe: true]) ==
               {:ok, "[[u|i]]"}
    end

    test "to_html renders a table cell inside an image as its alt text" do
      cell = %MDEx.TableCell{nodes: [%MDEx.Text{literal: "a"}]}
      paragraph = %MDEx.Paragraph{nodes: [%MDEx.Image{url: "u", nodes: [cell]}]}

      assert MDExNative.to_html(paragraph) == {:ok, "<p><img src=\"u\" alt=\"a\" /></p>"}
    end
  end

  describe "hand-built tables" do
    @rows [
      %MDEx.TableRow{
        header: true,
        nodes: [
          %MDEx.TableCell{nodes: [%MDEx.Text{literal: "a"}]},
          %MDEx.TableCell{nodes: [%MDEx.Text{literal: "b"}]}
        ]
      },
      %MDEx.TableRow{
        nodes: [
          %MDEx.TableCell{nodes: [%MDEx.Text{literal: "c"}]},
          %MDEx.TableCell{nodes: [%MDEx.Text{literal: "d"}]}
        ]
      }
    ]

    @grid_a %MDEx.GridTableCell{
      column: 0,
      nodes: [%MDEx.Paragraph{nodes: [%MDEx.Text{literal: "a"}]}]
    }
    @grid_b %MDEx.GridTableCell{
      column: 1,
      nodes: [%MDEx.Paragraph{nodes: [%MDEx.Text{literal: "b"}]}]
    }
    @no_columns %MDEx.GridTable{columns: [], nodes: [%MDEx.GridTableRow{nodes: [@grid_a]}]}
    @short_columns %MDEx.GridTable{
      columns: [%MDEx.GridTableColumn{}],
      nodes: [%MDEx.GridTableRow{nodes: [@grid_a, @grid_b]}]
    }

    test "to_html renders a table without alignments" do
      assert MDExNative.to_html(%MDEx.Table{nodes: @rows}) ==
               {:ok,
                "<table>\n<thead>\n<tr>\n<th>a</th>\n<th>b</th>\n</tr>\n</thead>\n<tbody>\n<tr>\n<td>c</td>\n<td>d</td>\n</tr>\n</tbody>\n</table>"}
    end

    test "to_html renders a table with fewer alignments than cells in a row" do
      table = %MDEx.Table{alignments: [:center], num_columns: 1, nodes: @rows}

      assert MDExNative.to_html(table) ==
               {:ok,
                "<table>\n<thead>\n<tr>\n<th align=\"center\">a</th>\n<th>b</th>\n</tr>\n</thead>\n<tbody>\n<tr>\n<td align=\"center\">c</td>\n<td>d</td>\n</tr>\n</tbody>\n</table>"}
    end

    test "to_html ignores the alignments past the cells in a row" do
      table = %MDEx.Table{alignments: [:left, :right, :center], num_columns: 3, nodes: @rows}

      assert MDExNative.to_html(table) ==
               {:ok,
                "<table>\n<thead>\n<tr>\n<th align=\"left\">a</th>\n<th align=\"right\">b</th>\n</tr>\n</thead>\n<tbody>\n<tr>\n<td align=\"left\">c</td>\n<td align=\"right\">d</td>\n</tr>\n</tbody>\n</table>"}
    end

    test "to_xml renders a table without alignments" do
      assert MDExNative.to_xml(%MDEx.Table{nodes: @rows}) ==
               {:ok,
                "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE document SYSTEM \"CommonMark.dtd\">\n<document xmlns=\"http://commonmark.org/xml/1.0\">\n  <table>\n    <table_header>\n      <table_cell>\n        <text xml:space=\"preserve\">a</text>\n      </table_cell>\n      <table_cell>\n        <text xml:space=\"preserve\">b</text>\n      </table_cell>\n    </table_header>\n    <table_row>\n      <table_cell>\n        <text xml:space=\"preserve\">c</text>\n      </table_cell>\n      <table_cell>\n        <text xml:space=\"preserve\">d</text>\n      </table_cell>\n    </table_row>\n  </table>\n</document>"}
    end

    test "to_xml renders a table with fewer alignments than cells in a row" do
      table = %MDEx.Table{alignments: [:center], num_columns: 1, nodes: @rows}

      assert MDExNative.to_xml(table) ==
               {:ok,
                "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE document SYSTEM \"CommonMark.dtd\">\n<document xmlns=\"http://commonmark.org/xml/1.0\">\n  <table>\n    <table_header>\n      <table_cell align=\"center\">\n        <text xml:space=\"preserve\">a</text>\n      </table_cell>\n      <table_cell>\n        <text xml:space=\"preserve\">b</text>\n      </table_cell>\n    </table_header>\n    <table_row>\n      <table_cell>\n        <text xml:space=\"preserve\">c</text>\n      </table_cell>\n      <table_cell>\n        <text xml:space=\"preserve\">d</text>\n      </table_cell>\n    </table_row>\n  </table>\n</document>"}
    end

    test "to_html renders a grid table without columns" do
      assert MDExNative.to_html(@no_columns) ==
               {:ok, "<table>\n<tbody>\n<tr>\n<td>a</td>\n</tr>\n</tbody>\n</table>"}
    end

    test "to_html renders a grid table with fewer columns than cells in a row" do
      assert MDExNative.to_html(@short_columns) ==
               {:ok, "<table>\n<tbody>\n<tr>\n<td>a</td>\n<td>b</td>\n</tr>\n</tbody>\n</table>"}
    end

    test "to_html with grid_table_widths writes an empty colgroup for a grid table without columns" do
      assert MDExNative.to_html(@no_columns, render: [grid_table_widths: true]) ==
               {:ok,
                "<table>\n<colgroup>\n</colgroup>\n<tbody>\n<tr>\n<td>a</td>\n</tr>\n</tbody>\n</table>"}
    end

    test "to_html with grid_table_widths writes only the given columns of a grid table" do
      assert MDExNative.to_html(@short_columns, render: [grid_table_widths: true]) ==
               {:ok,
                "<table>\n<colgroup>\n<col style=\"width:NaN%\" />\n</colgroup>\n<tbody>\n<tr>\n<td>a</td>\n<td>b</td>\n</tr>\n</tbody>\n</table>"}
    end

    test "to_html renders a grid table cell whose column is past the columns without alignment" do
      far = %MDEx.GridTableCell{
        column: 5_000_000_000,
        nodes: [%MDEx.Paragraph{nodes: [%MDEx.Text{literal: "b"}]}]
      }

      grid = %MDEx.GridTable{
        columns: [%MDEx.GridTableColumn{alignment: :center}],
        nodes: [%MDEx.GridTableRow{nodes: [@grid_a, far]}]
      }

      assert MDExNative.to_html(grid) ==
               {:ok,
                "<table>\n<tbody>\n<tr>\n<td align=\"center\">a</td>\n<td>b</td>\n</tr>\n</tbody>\n</table>"}
    end
  end

  describe "hand-built grid tables in Markdown" do
    @grid_options [extension: [grid_table: true]]

    grid_cell = fn column, colspan, rowspan ->
      %MDEx.GridTableCell{
        column: column,
        colspan: colspan,
        rowspan: rowspan,
        nodes: [%MDEx.Paragraph{nodes: [%MDEx.Text{literal: "x"}]}]
      }
    end

    grid = fn alignments, rows ->
      %MDEx.GridTable{
        columns: Enum.map(alignments, &%MDEx.GridTableColumn{alignment: &1}),
        nodes:
          Enum.map(rows, fn {section, cells} ->
            %MDEx.GridTableRow{section: section, nodes: cells}
          end)
      }
    end

    unfit = [
      {"a cell with colspan 0", grid.([:none, :none], [{:body, [grid_cell.(1, 0, 1)]}])},
      {"a cell with rowspan 0", grid.([:none], [{:body, [grid_cell.(0, 1, 0)]}])},
      {"a cell whose colspan runs past the last column",
       grid.([:none, :none], [{:body, [grid_cell.(1, 2, 1)]}])},
      {"a cell whose rowspan runs past the last row",
       grid.([:none], [{:body, [grid_cell.(0, 1, 2)]}])},
      {"a table with no columns", grid.([], [{:body, [grid_cell.(0, 1, 1)]}])},
      {"a body row that covers fewer columns than the table",
       grid.([:none, :left], [{:body, [grid_cell.(0, 1, 1)]}])},
      {"a head row that covers fewer columns than the table",
       grid.([:none, :left], [{:head, [grid_cell.(0, 1, 1)]}, {:body, [grid_cell.(0, 1, 1)]}])},
      {"a foot row that covers fewer columns than the table",
       grid.([:none, :right], [{:body, [grid_cell.(0, 1, 1)]}, {:foot, [grid_cell.(0, 1, 1)]}])},
      {"a head cell whose rowspan runs into an empty head row",
       grid.([:none, :center], [
         {:head, [grid_cell.(0, 1, 2)]},
         {:head, []},
         {:body, [grid_cell.(0, 1, 1)]}
       ])}
    ]

    for {name, source} <- unfit do
      @source source

      test "to_markdown returns DecodeError for #{name}" do
        assert {:error, %MDEx.DecodeError{}} = MDExNative.to_markdown(@source, @grid_options)
      end

      test "to_html renders #{name}" do
        assert {:ok, _html} = MDExNative.to_html(@source, @grid_options)
      end
    end

    @spanning_body grid.([:left, :none], [{:body, [grid_cell.(0, 2, 1)]}])
    @narrow_head grid.([:none, :left], [
                   {:head, [grid_cell.(0, 1, 1)]},
                   {:body, [grid_cell.(0, 2, 1)]}
                 ])
    @spanning_head grid.([:none, :left], [
                     {:head, [grid_cell.(0, 2, 1)]},
                     {:body, [grid_cell.(0, 1, 1)]}
                   ])

    test "to_markdown writes a body cell that spans every column" do
      assert MDExNative.to_markdown(@spanning_body, @grid_options) ==
               {:ok, "+:----+\n| x   |\n+-----+"}
    end

    test "to_markdown writes a head cell narrower than the body cell that spans it" do
      assert MDExNative.to_markdown(@narrow_head, @grid_options) ==
               {:ok, "+--+    \n| x|    \n+==+:==+\n| x    |\n+------+"}
    end

    test "to_markdown writes a spanning head cell over a narrower body cell" do
      assert MDExNative.to_markdown(@spanning_head, @grid_options) ==
               {:ok, "+------+\n| x    |\n+==+:==+\n| x|    \n+--+    "}
    end
  end

  describe "heading levels" do
    test "renders levels 1 to 6" do
      for level <- 1..6 do
        document = %{
          sourcepos: %MDEx.Sourcepos{},
          nodes: [%Heading{nodes: [%Text{literal: "x"}], level: level}]
        }

        assert MDExNative.to_html!(document) == "<h#{level}>x</h#{level}>"
      end
    end

    test "rejects levels outside 1 to 6 instead of truncating them" do
      for level <- [0, 7, 300, -1] do
        document = %{
          sourcepos: %MDEx.Sourcepos{},
          nodes: [%Heading{nodes: [%Text{literal: "x"}], level: level}]
        }

        assert {:error, %MDEx.DecodeError{}} =
                 MDExNative.to_html(document)
      end
    end
  end

  describe "parse time limit" do
    @slow_markdown String.duplicate("a *b* [c](d) ", 50_000)

    test "a parse past its time limit returns an error without partial output" do
      for function <- [:parse_document, :to_html, :to_xml] do
        assert {:error, %MDEx.ParseTimeExceededError{parse_time: 1} = error} =
                 apply(MDExNative, function, [@slow_markdown, [budget: [parse_time: 1]]])

        assert Exception.message(error) == "Markdown parsing exceeded its 1 ms time limit"

        assert_raise MDEx.ParseTimeExceededError, fn ->
          apply(MDExNative, :"#{function}!", [@slow_markdown, [budget: [parse_time: 1]]])
        end
      end
    end

    test "zero, nil, and a generous limit leave the output unchanged" do
      {:ok, html} = MDExNative.to_html(@slow_markdown)

      for budget <- [
            [parse_time: 0],
            [parse_time: 60_000],
            [parse_time: nil],
            nil
          ] do
        assert MDExNative.to_html(@slow_markdown, budget: budget) == {:ok, html}
      end
    end

    test "rejects a parse time that is not a non-negative integer" do
      for parse_time <- [-1, 1.5, "1000"] do
        assert {:error, %NimbleOptions.ValidationError{keys_path: [:budget], key: :parse_time}} =
                 MDExNative.to_html("# Hi", budget: [parse_time: parse_time])
      end
    end

    test "rejects a budget that is not a keyword list" do
      for budget <- [1_000, "1000", :fast] do
        assert {:error, %NimbleOptions.ValidationError{key: :budget}} =
                 MDExNative.to_html("# Hi", budget: budget)
      end
    end
  end

  describe "parse memory limit" do
    @large_markdown String.duplicate("a *b* [c](d) ", 50_000)

    test "a parse past its memory limit returns an error without partial output" do
      for function <- [:parse_document, :to_html, :to_xml] do
        assert {:error, %MDEx.ParseMemoryExceededError{parse_memory: 1_000} = error} =
                 apply(MDExNative, function, [
                   @large_markdown,
                   [budget: [parse_memory: 1_000]]
                 ])

        assert Exception.message(error) ==
                 "Markdown parsing exceeded its 1000 byte memory limit"

        assert_raise MDEx.ParseMemoryExceededError, fn ->
          apply(MDExNative, :"#{function}!", [
            @large_markdown,
            [budget: [parse_memory: 1_000]]
          ])
        end
      end
    end

    test "zero, nil, and a generous memory limit leave the output unchanged" do
      {:ok, html} = MDExNative.to_html(@large_markdown)

      for budget <- [[parse_memory: 0], [parse_memory: 1_000_000_000], [parse_memory: nil]] do
        assert MDExNative.to_html(@large_markdown, budget: budget) ==
                 {:ok, html}
      end
    end

    test "reports whichever limit the parse exceeded" do
      assert {:error, %MDEx.ParseMemoryExceededError{parse_memory: 1_000}} =
               MDExNative.to_html(@large_markdown,
                 budget: [parse_time: 60_000, parse_memory: 1_000]
               )

      assert {:error, %MDEx.ParseTimeExceededError{parse_time: 1}} =
               MDExNative.to_html(@large_markdown,
                 budget: [parse_time: 1, parse_memory: 1_000_000_000]
               )
    end

    test "counts memory the parse frees before it finishes" do
      markdown = "[a]: /" <> String.duplicate("x", 100_000)

      assert {:error, %MDEx.ParseMemoryExceededError{parse_memory: 65_536}} =
               MDExNative.parse_document(markdown, budget: [parse_memory: 65_536])
    end

    test "rejects a memory limit that is not a non-negative integer" do
      for parse_memory <- [-1, 1.5, "1000"] do
        assert {:error, %NimbleOptions.ValidationError{keys_path: [:budget], key: :parse_memory}} =
                 MDExNative.to_html("# Hi", budget: [parse_memory: parse_memory])
      end
    end
  end

  describe "wikilink embeds" do
    test "preserves embed flags and both title conventions through all renderers" do
      for {option, target} <- [
            wikilinks_title_after_pipe: "page|Label",
            wikilinks_title_before_pipe: "Label|page"
          ] do
        options = [extension: [{option, true}]]
        markdown = "![[#{target}]] [[#{target}]]"
        document = MDExNative.parse_document!(markdown, options)

        assert %{
                 nodes: [
                   %Paragraph{
                     nodes: [
                       %WikiLink{url: "page", embed: true, nodes: [%Text{literal: "Label"}]},
                       %Text{literal: " "},
                       %WikiLink{url: "page", embed: false}
                     ]
                   }
                 ]
               } = document

        html =
          ~s(<p><a href="page" data-wikilink="true">Label</a> <a href="page" data-wikilink="true">Label</a></p>)

        assert MDExNative.to_html!(markdown, options) == html
        assert MDExNative.to_html!(document, options) == html
        assert MDExNative.to_markdown!(document, options) == markdown

        xml = MDExNative.to_xml!(markdown, options)
        assert xml =~ ~s(<wikilink destination="page" embed="true">)
        assert xml =~ ~s(<wikilink destination="page" embed="false">)
        assert MDExNative.to_xml!(document, options) == xml

        ignore = [extension: [{option, true}, {:wikilinks_ignore_embeds, true}]]

        assert MDExNative.to_html!(markdown, ignore) ==
                 ~s(<p>![[#{target}]] <a href="page" data-wikilink="true">Label</a></p>)
      end
    end
  end

  test "renders wide tables with correct alignment across rows and separate tables" do
    columns = 1024
    header = Enum.map_join(1..columns, "|", &"h#{&1}")

    separators =
      Enum.map_join(1..columns, "|", fn i -> if rem(i, 2) == 1, do: ":--", else: "--:" end)

    row = Enum.map_join(1..columns, "|", &"v#{&1}")
    markdown = "#{header}\n#{separators}\n#{row}\n#{row}\n\ncenter\n:--:\nlast\n"
    options = [extension: [table: true]]

    headers =
      Enum.map_join(1..columns, fn i ->
        alignment = if rem(i, 2) == 1, do: "left", else: "right"
        ~s(<th align="#{alignment}">h#{i}</th>\n)
      end)

    cells =
      Enum.map_join(1..columns, fn i ->
        alignment = if rem(i, 2) == 1, do: "left", else: "right"
        ~s(<td align="#{alignment}">v#{i}</td>\n)
      end)

    expected =
      "<table>\n<thead>\n<tr>\n#{headers}</tr>\n</thead>\n<tbody>\n" <>
        "<tr>\n#{cells}</tr>\n<tr>\n#{cells}</tr>\n</tbody>\n</table>\n" <>
        "<table>\n<thead>\n<tr>\n<th align=\"center\">center</th>\n</tr>\n</thead>\n" <>
        "<tbody>\n<tr>\n<td align=\"center\">last</td>\n</tr>\n</tbody>\n</table>"

    assert MDExNative.to_html!(markdown, options) == expected
    document = MDExNative.parse_document!(markdown, options)
    assert MDExNative.to_html!(document, options) == expected
  end

  test "renders heading anchors using Comrak 0.54 markup" do
    assert MDExNative.to_html!("# Hello",
             extension: [header_id_prefix: "user-content-"]
           ) ==
             ~s(<h1 id="user-content-hello">Hello) <>
               ~s(<a href="#hello" aria-label="Link to heading 'Hello'" ) <>
               ~s(data-heading-content="Hello" class="anchor"></a></h1>)
  end

  test "renders LaTeX-delimited math when math_latex is enabled" do
    markdown = ~S"Inline \(1 + 2\) and display \[x = y\]"

    assert MDExNative.to_html!(markdown, extension: [math_latex: true]) ==
             "<p>Inline <span data-math-style=\"inline\">1 + 2</span> and display " <>
               "<span data-math-style=\"display\">x = y</span></p>"

    assert MDExNative.to_html!(markdown) ==
             "<p>Inline (1 + 2) and display [x = y]</p>"
  end

  test "parses supported node attributes into the document AST" do
    markdown = ~S"""
    # Heading {#title .primary data-level=1}

    ```elixir {#sample .wide data-ratio=100%}
    :ok
    ```

    `code`{.language-elixir}

    [link](https://example.com){#docs .external rel=nofollow} ![image](image.png){width=100%}
    """

    document =
      MDExNative.parse_document!(markdown,
        extension: [
          header_attributes: true,
          fenced_code_attributes: true,
          inline_code_attributes: true,
          link_attributes: true
        ]
      )

    assert %{
             nodes: [
               %Heading{
                 attrs: %Attributes{
                   id: "title",
                   classes: ["primary"],
                   pairs: [{"data-level", "1"}]
                 }
               },
               %CodeBlock{
                 info: "elixir",
                 attrs: %Attributes{
                   id: "sample",
                   classes: ["wide"],
                   pairs: [{"data-ratio", "100%"}]
                 }
               },
               %Paragraph{nodes: [%Code{attrs: %Attributes{classes: ["language-elixir"]}}]},
               %Paragraph{
                 nodes: [
                   %Link{
                     attrs: %Attributes{
                       id: "docs",
                       classes: ["external"],
                       pairs: [{"rel", "nofollow"}]
                     }
                   },
                   _,
                   %Image{attrs: %Attributes{pairs: [{"width", "100%"}]}}
                 ]
               }
             ]
           } = document
  end

  test "renders node attributes on links and images when unsafe" do
    markdown =
      "[link](https://example.com){#docs .external rel=nofollow} `code`{.lang} ![i](i.png){width=1}"

    extension = [inline_code_attributes: true, link_attributes: true]

    assert MDExNative.to_html!(markdown,
             extension: extension,
             render: [unsafe: true]
           ) ==
             ~s(<p><a href="https://example.com" id="docs" class="external" rel="nofollow">link</a> ) <>
               ~s(<code>code</code> ) <>
               ~s(<img src="i.png" alt="i" width="1" /></p>)

    assert MDExNative.to_html!(markdown, extension: extension) ==
             ~s(<p><a href="https://example.com">link</a> <code>code</code> <img src="i.png" alt="i" /></p>)
  end

  test "renders node attributes on every supported node with render.attributes" do
    markdown = """
    # Title {#t .c}

    ```rust {#main .n}
    fn main() {}
    ```

    [a](/u "T"){href=/v title=O .x} `c`{.y} ![i](i.png){width=1}
    """

    extension = [
      header_attributes: true,
      fenced_code_attributes: true,
      inline_code_attributes: true,
      link_attributes: true
    ]

    html =
      ~s(<h1 id="t" class="c">Title</h1>\n) <>
        ~s|<pre class="n" id="main"><code class="language-rust">fn main() {}\n</code></pre>\n| <>
        ~s(<p><a href="/u" title="T" class="x">a</a> <code class="y">c</code> <img src="i.png" alt="i" width="1" /></p>)

    assert MDExNative.to_html!(markdown,
             extension: extension,
             render: [unsafe: true, attributes: true]
           ) == html

    document = MDExNative.parse_document!(markdown, extension: extension)

    assert MDExNative.to_html!(document, render: [unsafe: true, attributes: true]) ==
             html

    assert MDExNative.to_html!(markdown,
             extension: extension,
             render: [unsafe: true]
           ) ==
             ~s|<h1>Title</h1>\n<pre><code class="language-rust">fn main() {}\n</code></pre>\n| <>
               ~s(<p><a href="/u" title="T" class="x">a</a> <code>c</code> <img src="i.png" alt="i" width="1" /></p>)

    assert MDExNative.to_html!(markdown,
             extension: extension,
             render: [attributes: true]
           ) ==
             ~s|<h1>Title</h1>\n<pre><code class="language-rust">fn main() {}\n</code></pre>\n| <>
               ~s(<p><a href="/u" title="T">a</a> <code>c</code> <img src="i.png" alt="i" /></p>)

    assert MDExNative.to_markdown!(document, extension: extension) ==
             ~s|# Title {#t .c}\n\n```rust {#main .n}\nfn main() {}\n```\n\n| <>
               ~s|[a](/u "T"){.x href="/v" title=O} `c`{.y} ![i](i.png){width=1}|
  end

  test "renders node attributes set on a document, skipping unsafe keys" do
    document = %{
      sourcepos: %MDEx.Sourcepos{},
      nodes: [
        %Paragraph{
          nodes: [
            %Link{
              url: "https://example.com",
              title: "",
              nodes: [%Text{literal: "link"}],
              attrs: %Attributes{pairs: [{"target", "_blank"}, {~s(bad" onclick="x), "y"}]}
            }
          ]
        }
      ]
    }

    for render <- [[unsafe: true], [unsafe: true, attributes: true]] do
      assert MDExNative.to_html!(document, render: render) ==
               ~s(<p><a href="https://example.com" target="_blank">link</a></p>)
    end

    assert MDExNative.to_html!(document) ==
             ~s(<p><a href="https://example.com">link</a></p>)

    assert MDExNative.to_markdown!(document, extension: [link_attributes: true]) ==
             "[link](https://example.com){target=_blank}"
  end

  test "renders alerts with semantic HTML" do
    markdown = "> [!note]\n> Something of note"

    assert MDExNative.to_html!(markdown,
             extension: [alerts: true],
             render: [alert_style: :semantic]
           ) ==
             "<aside class=\"admonition note\">\n" <>
               "<p class=\"admonition-title\">Note</p>\n" <>
               "<p>Something of note</p>\n" <>
               "</aside>"
  end

  test "renders markdown with sanitize keyword options" do
    assert MDExNative.to_html!("<h1>Title</h1><p>Content</p>",
             render: [unsafe: true],
             sanitize: [rm_tags: ["h1"]]
           ) == "Title<p>Content</p>"
  end

  test "render functions drop only the trailing line endings" do
    greentext = [extension: [greentext: true]]

    assert MDExNative.to_markdown!(MDExNative.parse_document!("> \n", greentext), greentext) ==
             "> "

    assert MDExNative.to_html!("") == ""
    assert MDExNative.to_markdown!(MDExNative.parse_document!("")) == ""

    document = MDExNative.parse_document!("a\r\n\r\n")

    for result <- [
          MDExNative.to_html!("a\r\n\r\n"),
          MDExNative.to_xml!("a\r\n\r\n"),
          MDExNative.to_html!(document),
          MDExNative.to_xml!(document),
          MDExNative.to_markdown!(document)
        ] do
      refute String.ends_with?(result, ["\r", "\n"])
    end
  end

  test "render functions return rendered strings" do
    assert MDExNative.to_html!("**bold**") == "<p><strong>bold</strong></p>"
    assert MDExNative.to_xml!("# Hello") =~ ~s(<heading level="1">)
  end

  test "preserves curly braces in code by default" do
    markdown = """
    Inline `%{}`.

    ```elixir
    %{}
    ```
    """

    assert MDExNative.to_html!(markdown) ==
             "<p>Inline <code>%{}</code>.</p>\n" <>
               "<pre><code class=\"language-elixir\">%{}\n</code></pre>"
  end

  test "escapes curly braces in code when phoenix_heex is enabled" do
    markdown = """
    Inline `%{}`.

    ```elixir
    %{}
    ```
    """

    assert MDExNative.to_html!(markdown, extension: [phoenix_heex: true]) ==
             "<p>Inline <code>%&lbrace;&rbrace;</code>.</p>\n" <>
               "<pre><code class=\"language-elixir\">%&lbrace;&rbrace;\n</code></pre>"
  end

  test "renders parsed documents" do
    document = MDExNative.parse_document!("# Hello")

    assert MDExNative.to_html!(document) == "<h1>Hello</h1>"
    assert MDExNative.to_xml!(document) =~ ~s(<heading level="1">)
    assert MDExNative.to_markdown!(document) == "# Hello"
  end

  test "to_html escapes curly braces in code only when phoenix_heex is enabled" do
    document = %{
      sourcepos: %MDEx.Sourcepos{},
      nodes: [
        %MDEx.CodeBlock{
          info: "elixir",
          literal: "%{}\n"
        }
      ]
    }

    assert MDExNative.to_html!(document) ==
             "<pre><code class=\"language-elixir\">%{}\n</code></pre>"

    assert MDExNative.to_html!(document, extension: [phoenix_heex: true]) ==
             "<pre><code class=\"language-elixir\">%&lbrace;&rbrace;\n</code></pre>"
  end

  test "parses a mixed markdown document and renders it from the document AST" do
    markdown = """
    # Release Notes

    Intro with **bold**, _emphasis_, [a link](https://example.com), and `inline code`.

    > A quote with nested content.
    >
    > - quoted item
    > - another quoted item

    1. first
    2. second

    - [x] shipped
    - [ ] pending

    ```elixir
    IO.puts("hello")
    ```

    | Name | Value |
    | ---- | ----- |
    | one  | 1     |
    | two  | 2     |
    """

    options = [extension: [tasklist: true, table: true]]
    document = MDExNative.parse_document!(markdown, options)

    assert document == %{
             sourcepos: %MDEx.Sourcepos{},
             nodes: [
               %MDEx.Heading{
                 nodes: [
                   %MDEx.Text{
                     literal: "Release Notes",
                     sourcepos: %MDEx.Sourcepos{start: {1, 3}, end: {1, 15}}
                   }
                 ],
                 level: 1,
                 setext: false,
                 closed: false,
                 sourcepos: %MDEx.Sourcepos{start: {1, 1}, end: {1, 15}}
               },
               %MDEx.Paragraph{
                 nodes: [
                   %MDEx.Text{
                     literal: "Intro with ",
                     sourcepos: %MDEx.Sourcepos{start: {3, 1}, end: {3, 11}}
                   },
                   %MDEx.Strong{
                     nodes: [
                       %MDEx.Text{
                         literal: "bold",
                         sourcepos: %MDEx.Sourcepos{start: {3, 14}, end: {3, 17}}
                       }
                     ],
                     sourcepos: %MDEx.Sourcepos{start: {3, 12}, end: {3, 19}}
                   },
                   %MDEx.Text{
                     literal: ", ",
                     sourcepos: %MDEx.Sourcepos{start: {3, 20}, end: {3, 21}}
                   },
                   %MDEx.Emph{
                     nodes: [
                       %MDEx.Text{
                         literal: "emphasis",
                         sourcepos: %MDEx.Sourcepos{start: {3, 23}, end: {3, 30}}
                       }
                     ],
                     sourcepos: %MDEx.Sourcepos{start: {3, 22}, end: {3, 31}}
                   },
                   %MDEx.Text{
                     literal: ", ",
                     sourcepos: %MDEx.Sourcepos{start: {3, 32}, end: {3, 33}}
                   },
                   %MDEx.Link{
                     nodes: [
                       %MDEx.Text{
                         literal: "a link",
                         sourcepos: %MDEx.Sourcepos{start: {3, 35}, end: {3, 40}}
                       }
                     ],
                     url: "https://example.com",
                     title: "",
                     sourcepos: %MDEx.Sourcepos{start: {3, 34}, end: {3, 62}}
                   },
                   %MDEx.Text{
                     literal: ", and ",
                     sourcepos: %MDEx.Sourcepos{start: {3, 63}, end: {3, 68}}
                   },
                   %MDEx.Code{
                     num_backticks: 1,
                     literal: "inline code",
                     sourcepos: %MDEx.Sourcepos{start: {3, 69}, end: {3, 81}}
                   },
                   %MDEx.Text{
                     literal: ".",
                     sourcepos: %MDEx.Sourcepos{start: {3, 82}, end: {3, 82}}
                   }
                 ],
                 sourcepos: %MDEx.Sourcepos{start: {3, 1}, end: {3, 82}}
               },
               %MDEx.BlockQuote{
                 nodes: [
                   %MDEx.Paragraph{
                     nodes: [
                       %MDEx.Text{
                         literal: "A quote with nested content.",
                         sourcepos: %MDEx.Sourcepos{start: {5, 3}, end: {5, 30}}
                       }
                     ],
                     sourcepos: %MDEx.Sourcepos{start: {5, 3}, end: {5, 30}}
                   },
                   %MDEx.List{
                     nodes: [
                       %MDEx.ListItem{
                         nodes: [
                           %MDEx.Paragraph{
                             nodes: [
                               %MDEx.Text{
                                 literal: "quoted item",
                                 sourcepos: %MDEx.Sourcepos{
                                   start: {7, 5},
                                   end: {7, 15}
                                 }
                               }
                             ],
                             sourcepos: %MDEx.Sourcepos{start: {7, 5}, end: {7, 15}}
                           }
                         ],
                         list_type: :bullet,
                         marker_offset: 0,
                         padding: 2,
                         start: 1,
                         delimiter: :period,
                         bullet_char: "-",
                         tight: false,
                         is_task_list: false,
                         sourcepos: %MDEx.Sourcepos{start: {7, 3}, end: {7, 15}}
                       },
                       %MDEx.ListItem{
                         nodes: [
                           %MDEx.Paragraph{
                             nodes: [
                               %MDEx.Text{
                                 literal: "another quoted item",
                                 sourcepos: %MDEx.Sourcepos{
                                   start: {8, 5},
                                   end: {8, 23}
                                 }
                               }
                             ],
                             sourcepos: %MDEx.Sourcepos{start: {8, 5}, end: {8, 23}}
                           }
                         ],
                         list_type: :bullet,
                         marker_offset: 0,
                         padding: 2,
                         start: 1,
                         delimiter: :period,
                         bullet_char: "-",
                         tight: false,
                         is_task_list: false,
                         sourcepos: %MDEx.Sourcepos{start: {8, 3}, end: {8, 23}}
                       }
                     ],
                     list_type: :bullet,
                     marker_offset: 0,
                     padding: 2,
                     start: 1,
                     delimiter: :period,
                     bullet_char: "-",
                     tight: true,
                     is_task_list: false,
                     sourcepos: %MDEx.Sourcepos{start: {7, 3}, end: {8, 23}}
                   }
                 ],
                 sourcepos: %MDEx.Sourcepos{start: {5, 1}, end: {8, 23}}
               },
               %MDEx.List{
                 nodes: [
                   %MDEx.ListItem{
                     nodes: [
                       %MDEx.Paragraph{
                         nodes: [
                           %MDEx.Text{
                             literal: "first",
                             sourcepos: %MDEx.Sourcepos{start: {10, 4}, end: {10, 8}}
                           }
                         ],
                         sourcepos: %MDEx.Sourcepos{start: {10, 4}, end: {10, 8}}
                       }
                     ],
                     list_type: :ordered,
                     marker_offset: 0,
                     padding: 3,
                     start: 1,
                     delimiter: :period,
                     bullet_char: "",
                     tight: false,
                     is_task_list: false,
                     sourcepos: %MDEx.Sourcepos{start: {10, 1}, end: {10, 8}}
                   },
                   %MDEx.ListItem{
                     nodes: [
                       %MDEx.Paragraph{
                         nodes: [
                           %MDEx.Text{
                             literal: "second",
                             sourcepos: %MDEx.Sourcepos{start: {11, 4}, end: {11, 9}}
                           }
                         ],
                         sourcepos: %MDEx.Sourcepos{start: {11, 4}, end: {11, 9}}
                       }
                     ],
                     list_type: :ordered,
                     marker_offset: 0,
                     padding: 3,
                     start: 2,
                     delimiter: :period,
                     bullet_char: "",
                     tight: false,
                     is_task_list: false,
                     sourcepos: %MDEx.Sourcepos{start: {11, 1}, end: {11, 9}}
                   }
                 ],
                 list_type: :ordered,
                 marker_offset: 0,
                 padding: 3,
                 start: 1,
                 delimiter: :period,
                 bullet_char: "",
                 tight: true,
                 is_task_list: false,
                 sourcepos: %MDEx.Sourcepos{start: {10, 1}, end: {11, 9}}
               },
               %MDEx.List{
                 nodes: [
                   %MDEx.TaskItem{
                     nodes: [
                       %MDEx.Paragraph{
                         nodes: [
                           %MDEx.Text{
                             literal: "shipped",
                             sourcepos: %MDEx.Sourcepos{
                               start: {13, 7},
                               end: {13, 13}
                             }
                           }
                         ],
                         sourcepos: %MDEx.Sourcepos{start: {13, 7}, end: {13, 13}}
                       }
                     ],
                     checked: true,
                     marker: "x",
                     sourcepos: %MDEx.Sourcepos{start: {13, 1}, end: {13, 13}}
                   },
                   %MDEx.TaskItem{
                     nodes: [
                       %MDEx.Paragraph{
                         nodes: [
                           %MDEx.Text{
                             literal: "pending",
                             sourcepos: %MDEx.Sourcepos{
                               start: {14, 7},
                               end: {14, 13}
                             }
                           }
                         ],
                         sourcepos: %MDEx.Sourcepos{start: {14, 7}, end: {14, 13}}
                       }
                     ],
                     checked: false,
                     marker: "",
                     sourcepos: %MDEx.Sourcepos{start: {14, 1}, end: {14, 13}}
                   }
                 ],
                 list_type: :bullet,
                 marker_offset: 0,
                 padding: 2,
                 start: 1,
                 delimiter: :period,
                 bullet_char: "-",
                 tight: true,
                 is_task_list: true,
                 sourcepos: %MDEx.Sourcepos{start: {13, 1}, end: {14, 13}}
               },
               %MDEx.CodeBlock{
                 nodes: [],
                 fenced: true,
                 fence_char: "`",
                 fence_length: 3,
                 fence_offset: 0,
                 info: "elixir",
                 literal: "IO.puts(\"hello\")\n",
                 closed: true,
                 sourcepos: %MDEx.Sourcepos{start: {16, 1}, end: {18, 3}}
               },
               %MDEx.Table{
                 nodes: [
                   %MDEx.TableRow{
                     nodes: [
                       %MDEx.TableCell{
                         nodes: [
                           %MDEx.Text{
                             literal: "Name",
                             sourcepos: %MDEx.Sourcepos{start: {20, 3}, end: {20, 6}}
                           }
                         ],
                         sourcepos: %MDEx.Sourcepos{start: {20, 2}, end: {20, 7}}
                       },
                       %MDEx.TableCell{
                         nodes: [
                           %MDEx.Text{
                             literal: "Value",
                             sourcepos: %MDEx.Sourcepos{
                               start: {20, 10},
                               end: {20, 14}
                             }
                           }
                         ],
                         sourcepos: %MDEx.Sourcepos{start: {20, 9}, end: {20, 15}}
                       }
                     ],
                     header: true,
                     sourcepos: %MDEx.Sourcepos{start: {20, 1}, end: {20, 16}}
                   },
                   %MDEx.TableRow{
                     nodes: [
                       %MDEx.TableCell{
                         nodes: [
                           %MDEx.Text{
                             literal: "one",
                             sourcepos: %MDEx.Sourcepos{start: {22, 3}, end: {22, 5}}
                           }
                         ],
                         sourcepos: %MDEx.Sourcepos{start: {22, 2}, end: {22, 7}}
                       },
                       %MDEx.TableCell{
                         nodes: [
                           %MDEx.Text{
                             literal: "1",
                             sourcepos: %MDEx.Sourcepos{
                               start: {22, 10},
                               end: {22, 10}
                             }
                           }
                         ],
                         sourcepos: %MDEx.Sourcepos{start: {22, 9}, end: {22, 15}}
                       }
                     ],
                     header: false,
                     sourcepos: %MDEx.Sourcepos{start: {22, 1}, end: {22, 16}}
                   },
                   %MDEx.TableRow{
                     nodes: [
                       %MDEx.TableCell{
                         nodes: [
                           %MDEx.Text{
                             literal: "two",
                             sourcepos: %MDEx.Sourcepos{start: {23, 3}, end: {23, 5}}
                           }
                         ],
                         sourcepos: %MDEx.Sourcepos{start: {23, 2}, end: {23, 7}}
                       },
                       %MDEx.TableCell{
                         nodes: [
                           %MDEx.Text{
                             literal: "2",
                             sourcepos: %MDEx.Sourcepos{
                               start: {23, 10},
                               end: {23, 10}
                             }
                           }
                         ],
                         sourcepos: %MDEx.Sourcepos{start: {23, 9}, end: {23, 15}}
                       }
                     ],
                     header: false,
                     sourcepos: %MDEx.Sourcepos{start: {23, 1}, end: {23, 16}}
                   }
                 ],
                 alignments: [:none, :none],
                 num_columns: 2,
                 num_rows: 3,
                 num_nonempty_cells: 6,
                 sourcepos: %MDEx.Sourcepos{start: {20, 1}, end: {23, 16}}
               }
             ],
             sourcepos: %MDEx.Sourcepos{start: {1, 1}, end: {23, 16}}
           }

    assert MDExNative.to_html!(document, options) ==
             MDExNative.to_html!(markdown, options)
  end

  test "parses deeply nested documents without crashing the NIF" do
    markdown = String.duplicate("> ", 5_000) <> "boom"
    assert %{} = MDExNative.parse_document!(markdown)
  end

  test "renders deeply nested manually constructed documents without crashing the NIF" do
    text = %MDEx.Text{literal: "boom"}

    nodes = [
      Enum.reduce(1..5_000, text, fn _, child ->
        %MDEx.BlockQuote{nodes: [child]}
      end)
    ]

    document = %{sourcepos: %MDEx.Sourcepos{}, nodes: nodes}

    assert is_binary(MDExNative.to_html!(document))
  end

  test "to_html renders arbitrary escaped tag literals as text" do
    document = %{
      sourcepos: %MDEx.Sourcepos{},
      nodes: [
        %Paragraph{
          nodes: [%EscapedTag{literal: "<script>alert(1)</script>"}]
        }
      ]
    }

    assert MDExNative.to_html!(document, render: [unsafe: true], sanitize: nil) ==
             "<p>&lt;script&gt;alert(1)&lt;/script&gt;</p>"
  end

  test "to_html preserves Comrak escaped tag delimiter tokens" do
    document = %{
      sourcepos: %MDEx.Sourcepos{},
      nodes: [
        %Paragraph{
          nodes: [
            %EscapedTag{
              literal: "|",
              nodes: [%MDEx.Text{literal: "spoiler"}]
            }
          ]
        }
      ]
    }

    assert MDExNative.to_html!(document, render: [unsafe: true], sanitize: nil) ==
             "<p>|spoiler|</p>"
  end

  describe "escaped character spans" do
    @escaped_options [parse: [escaped_char_spans: true], render: [escaped_char_spans: true]]

    test "parse_document nests the escaped character in the declared :nodes field" do
      assert %{
               nodes: [
                 %Paragraph{
                   nodes: [
                     %Escaped{nodes: [%Text{literal: "*"}]},
                     %Text{literal: "escaped"},
                     %Escaped{nodes: [%Text{literal: "*"}]}
                   ]
                 }
               ]
             } = MDExNative.parse_document!(~S(\*escaped\*), @escaped_options)
    end

    test "Escaped children survive struct reconstruction" do
      document = MDExNative.parse_document!(~S(\*escaped\*), @escaped_options)
      escaped = document.nodes |> hd() |> Map.fetch!(:nodes) |> hd()

      rebuilt = struct(Escaped, Map.from_struct(escaped))

      assert rebuilt == escaped
      assert %Escaped{nodes: [%Text{literal: "*"}]} = rebuilt
    end

    test "to_markdown and to_xml round trip the escaped character" do
      document = MDExNative.parse_document!(~S(\*escaped\*), @escaped_options)
      xml = MDExNative.to_xml!(document, @escaped_options)

      assert MDExNative.to_markdown!(document, @escaped_options) ==
               "\\*escaped\\*"

      assert xml =~ ~r{<escaped>\s*<text xml:space="preserve">\*</text>\s*</escaped>}
      refute xml =~ "<escaped />"
    end

    test "renders a manually built Escaped node" do
      document = %{
        sourcepos: %MDEx.Sourcepos{},
        nodes: [%Paragraph{nodes: [%Escaped{nodes: [%Text{literal: "*"}]}]}]
      }

      assert MDExNative.to_markdown!(document, @escaped_options) == "\\*"

      assert MDExNative.to_html!(document, @escaped_options) ==
               "<p><span data-escaped-char>*</span></p>"
    end
  end

  test "raises when lumis is requested but no syntax highlighter is compiled" do
    error =
      assert_raise MDEx.SyntaxHighlightError, fn ->
        MDExNative.to_html!(@code_block_markdown,
          syntax_highlight: [
            engine: :lumis,
            opts: [
              formatter:
                {:html_inline, theme: "catppuccin_macchiato", pre_class: "code-block-example"}
            ]
          ]
        )
      end

    assert error.message =~ "Lumis is not enabled."
    assert error.message =~ "config :mdex_native, syntax_highlighter: :lumis"
  end

  test "keeps Syntect options off the Lumis conversion path" do
    assert MDExNative.to_html!(@code_block_markdown,
             syntax_highlight: [engine: :syntect, opts: [theme: "InspiredGitHub"]]
           ) =~ "syntax-highlighting"
  rescue
    error in MDEx.SyntaxHighlightError -> assert error.message =~ "Syntect is not enabled."
  end

  test "non-bang functions return ok and error tuples" do
    {:ok, document} = MDExNative.parse_document("# Hi")
    assert %{nodes: [%Heading{}]} = document

    assert MDExNative.to_html("# Hi") == {:ok, "<h1>Hi</h1>"}
    assert {:ok, "<?xml" <> _} = MDExNative.to_xml("# Hi")
    assert MDExNative.to_html(document) == {:ok, "<h1>Hi</h1>"}
    assert {:ok, "<?xml" <> _} = MDExNative.to_xml(document)
    assert MDExNative.to_markdown(document) == {:ok, "# Hi"}

    for engine <- [:lumis, :syntect] do
      options = [syntax_highlight: [engine: engine]]

      assert {:error, %MDEx.SyntaxHighlightError{message: message}} =
               MDExNative.to_html(@code_block_markdown, options)

      assert message =~ "is not enabled."

      assert {:error, %MDEx.SyntaxHighlightError{}} =
               MDExNative.to_html(
                 MDExNative.parse_document!(@code_block_markdown),
                 options
               )
    end
  end

  test "raises when syntect is requested but no syntax highlighter is compiled" do
    error =
      assert_raise MDEx.SyntaxHighlightError, fn ->
        MDExNative.to_html!(@code_block_markdown,
          syntax_highlight: [engine: :syntect]
        )
      end

    assert error.message =~ "Syntect is not enabled."
    assert error.message =~ "config :mdex_native, syntax_highlighter: :syntect"
  end

  test "does not syntax highlight when syntax_highlight is absent" do
    assert MDExNative.to_html!(@code_block_markdown) ==
             "<pre><code class=\"language-elixir\">IO.puts(&quot;Hello&quot;)\n</code></pre>"
  end

  test "does not syntax highlight when syntax_highlight is nil" do
    assert MDExNative.to_html!(@code_block_markdown, syntax_highlight: nil) ==
             "<pre><code class=\"language-elixir\">IO.puts(&quot;Hello&quot;)\n</code></pre>"
  end

  test "does not syntax highlight when syntax_highlight is false" do
    assert MDExNative.to_html!(@code_block_markdown, syntax_highlight: false) ==
             "<pre><code class=\"language-elixir\">IO.puts(&quot;Hello&quot;)\n</code></pre>"
  end

  describe "safe_html/2" do
    @unsafe ~s|<p onclick="x">a & b</p><script>x</script><code>{:ok}</code>|

    test "takes the options and defaults of MDEx.safe_html/2" do
      assert MDExNative.safe_html(@unsafe) ==
               "&lt;p&gt;a &amp;amp; b&lt;&#x2f;p&gt;&lt;code&gt;&lbrace;:ok&rbrace;&lt;&#x2f;code&gt;"

      assert MDExNative.safe_html(@unsafe, escape: [content: false]) ==
               "<p>a &amp; b</p><code>&lbrace;:ok&rbrace;</code>"

      assert MDExNative.safe_html(@unsafe, escape: [content: false, curly_braces_in_code: false]) ==
               "<p>a &amp; b</p><code>{:ok}</code>"

      assert MDExNative.safe_html(@unsafe,
               sanitize: [rm_tags: ["p"]],
               escape: [content: false]
             ) ==
               "a &amp; b<code>&lbrace;:ok&rbrace;</code>"
    end

    test "sanitize: nil is the default sanitizer and sanitize: false turns it off" do
      for escape <- [[], [content: false], [content: false, curly_braces_in_code: false]] do
        assert MDExNative.safe_html(@unsafe, sanitize: nil, escape: escape) ==
                 MDExNative.safe_html(@unsafe, escape: escape)

        assert MDExNative.safe_html(@unsafe, sanitize: nil, escape: escape) ==
                 MDExNative.safe_html(@unsafe, sanitize: [], escape: escape)
      end

      assert MDExNative.safe_html(@unsafe, sanitize: nil, escape: [content: false]) ==
               "<p>a &amp; b</p><code>&lbrace;:ok&rbrace;</code>"

      assert MDExNative.safe_html(@unsafe,
               sanitize: false,
               escape: [content: false, curly_braces_in_code: false]
             ) == @unsafe
    end

    test "escape: nil gives the defaults and nil inside escape: means true" do
      for sanitize <- [nil, false],
          {escape, same_as} <- [
            {nil, []},
            {[content: nil], [content: true]},
            {[curly_braces_in_code: nil], [curly_braces_in_code: true]},
            {[content: false, curly_braces_in_code: nil], [content: false]}
          ] do
        assert {sanitize, escape,
                MDExNative.safe_html(@unsafe, sanitize: sanitize, escape: escape)} ==
                 {sanitize, escape,
                  MDExNative.safe_html(@unsafe, sanitize: sanitize, escape: same_as)}
      end
    end

    test "raises what MDEx.safe_html/2 raises for an unknown option, at the top level and inside escape:" do
      for {options, key, message} <- [
            {[unknown: true], :unknown, "unknown option :unknown"},
            {[escape_content: false], :escape_content, "unknown option :escape_content"},
            {[sanitize: false, escape: [unknown: true]], :unknown, "unknown option :unknown"},
            {[escape: [:curly_braces_in_code]], nil,
             "expected options to be a keyword list, got: [:curly_braces_in_code]"},
            {[escape: false], nil, "expected options to be a keyword list, got: false"},
            {[escape: true], nil, "expected options to be a keyword list, got: true"},
            {:x, nil, "expected options to be a keyword list, got: :x"}
          ] do
        error =
          assert_raise NimbleOptions.ValidationError, fn ->
            MDExNative.safe_html("<p>ok</p>", options)
          end

        assert {error.key, Exception.message(error)} == {key, message}
      end
    end

    test "MDExNative.Ammonia.safe_html/2 keeps its 0.4.0 options and returns what escape: [content: false] returns" do
      html = ~s|<script>x</script><h1>Title</h1><p><code>{:ok}</code></p>|

      assert MDExNative.Ammonia.safe_html(html) ==
               MDExNative.safe_html(html, escape: [content: false])

      assert MDExNative.Ammonia.safe_html(html,
               sanitize: [rm_tags: ["h1"]],
               escape_curly_braces_in_code: false
             ) ==
               MDExNative.safe_html(html,
                 sanitize: [rm_tags: ["h1"]],
                 escape: [content: false, curly_braces_in_code: false]
               )

      assert MDExNative.Ammonia.safe_html(html, escape_content: true) ==
               MDExNative.safe_html(html)

      assert_raise ArgumentError, fn ->
        MDExNative.Ammonia.safe_html(html, escape: [content: false])
      end

      assert_raise FunctionClauseError, fn ->
        MDExNative.Ammonia.safe_html(html, sanitize: false)
      end
    end
  end

  describe "safe_html/2 sanitize options" do
    test "the default keeps class and filters style on span as MDEx's default sanitize options do" do
      assert MDExNative.safe_html(~s|<span class="k" style="color:red;position:fixed">x</span>|,
               escape: [content: false]
             ) ==
               ~s|<span class="k" style="color:red">x</span>|
    end

    test "a keyword list merges over MDEx's default sanitize options and keeps their link_rel" do
      assert MDExNative.safe_html(~s|<a href="https://e.com/p">x</a>|,
               sanitize: [rm_tags: ["h1"]],
               escape: [content: false]
             ) ==
               ~s|<a href="https://e.com/p" rel="noopener noreferrer">x</a>|
    end

    @attribute_fragments for tag <- ~w(code div pre span),
                             attribute <- [
                               ~s|class="x y"|,
                               ~s|style="color: red; position: fixed"|,
                               ~s|tabindex="1"|,
                               ~s|translate="no"|,
                               ~s|data-line="3"|
                             ],
                             do: "<#{tag} #{attribute}>t</#{tag}>"

    @migration_html ~s|<h1 id="h">T</h1><p title="p">a <a href="https://e.x/" rel="me">l</a> <a href="javascript:x">j</a> <a href="/r">r</a></p><x-y data-k="v">c</x-y><span class="s">s</span><pre><code class="language-elixir">x</code></pre><!-- c --><script>x</script><img src="ftp://e.x/i.png">|

    test ":clean gives the bytes of MDEx.Options.clean_sanitize_options/0 for all attribute fragments joined" do
      html = Enum.join(@attribute_fragments)

      assert MDExNative.safe_html(html, sanitize: :clean, escape: [content: false]) ==
               MDExNative.safe_html(html,
                 sanitize: MDEx.Options.clean_sanitize_options(),
                 escape: [content: false]
               )
    end

    for html <- @attribute_fragments do
      @html html

      test ":clean gives the bytes of MDEx.Options.clean_sanitize_options/0 for #{html}" do
        assert MDExNative.safe_html(@html, sanitize: :clean, escape: [content: false]) ==
                 MDExNative.safe_html(@html,
                   sanitize: MDEx.Options.clean_sanitize_options(),
                   escape: [content: false]
                 )
      end
    end

    clean = MDEx.Options.clean_sanitize_options() ++ [link_rel: nil]

    for {old, new} <- [
          {:default, :clean},
          {:clean, :clean},
          {{:custom, %{}}, clean},
          {[], clean},
          {{:custom, %{tags: %{rm: ["h1"]}}}, Keyword.merge(clean, rm_tags: ["h1"])},
          {[rm_tags: ["h1"]], Keyword.merge(clean, rm_tags: ["h1"])},
          {{:custom, %{tags: %{set: ["p", "a"]}}}, Keyword.merge(clean, tags: ["p", "a"])},
          {{:custom, %{tags: %{add: ["x-y"]}, tag_attributes: %{add: %{"x-y" => ["data-k"]}}}},
           Keyword.merge(clean, add_tags: ["x-y"], add_tag_attributes: %{"x-y" => ["data-k"]})},
          {[add_tags: ["x-y"], add_tag_attributes: %{"x-y" => ["data-k"]}],
           Keyword.merge(clean, add_tags: ["x-y"], add_tag_attributes: %{"x-y" => ["data-k"]})},
          {{:custom, %{generic_attributes: %{add: ["id"], rm: ["title"]}}},
           Keyword.merge(clean,
             add_generic_attributes: ["id"],
             rm_generic_attributes: ["title"]
           )},
          {{:custom, %{url_schemes: %{rm: ["ftp"]}, url_relative: :deny}},
           Keyword.merge(clean, rm_url_schemes: ["ftp"], url_relative: :deny)},
          {{:custom, %{link_rel: "noopener", strip_comments: false}},
           Keyword.merge(clean, link_rel: "noopener", strip_comments: false)},
          {{:custom, %{clean_content_tags: %{add: ["x-y"]}}},
           Keyword.merge(clean, add_clean_content_tags: ["x-y"])},
          {{:custom, %{set_tag_attribute_values: %{add: %{"p" => %{"data-s" => "1"}}}}},
           Keyword.merge(clean, set_tag_attribute_value: %{"p" => %{"data-s" => "1"}})},
          {{:custom, %{allowed_classes: %{set: %{"span" => ["s"]}}}},
           Keyword.merge(clean, allowed_classes: %{"span" => ["s"]})},
          {{:custom, %{id_prefix: "u-", generic_attributes: %{add: ["id"]}}},
           Keyword.merge(clean, id_prefix: "u-", add_generic_attributes: ["id"])}
        ] do
      @old old
      @new new

      test "MDExNative.safe_html/2 gives the bytes of the 0.4.0 MDExNative.Ammonia.safe_html/2 with sanitize: #{inspect(old)}" do
        assert MDExNative.Ammonia.safe_html(@migration_html, sanitize: @old) ==
                 MDExNative.safe_html(@migration_html, sanitize: @new, escape: [content: false])
      end
    end

    property "safe_html/2 returns a string for valid sanitize options" do
      check all(sanitize <- valid_sanitize_options(), max_runs: 200) do
        assert is_binary(MDExNative.safe_html(@migration_html, sanitize: sanitize))
      end
    end

    property "to_html/2 returns ok for valid sanitize options" do
      check all(sanitize <- valid_sanitize_options(), max_runs: 200) do
        assert {:ok, _html} =
                 MDExNative.to_html(@migration_html, render: [unsafe: true], sanitize: sanitize)
      end
    end
  end

  describe "MDExNative.SyntaxHighlight.legacy/1" do
    test "reads the Lumis 0.10 wire format back into the options a caller writes" do
      theme = %{__struct__: Lumis.Theme, name: "dracula"}

      wire = %{
        engine: :lumis,
        opts: %{
          language: nil,
          rainbow_brackets: true,
          formatter:
            {:html_inline,
             %{
               structure: :block,
               theme: {:string, "dracula"},
               pre_class: nil,
               pre_attrs: [{"id", "x"}],
               code_attrs: [],
               italic: false,
               include_highlights: false,
               highlight_lines: %{
                 __struct__: Lumis.HTMLInlineHighlightLines,
                 lines: [{:single, 1}, {:range, %{start: 3, end: 9, step: 2}}],
                 style: {:style, %{style: "color: red"}},
                 class: nil
               },
               line_numbers: false,
               header: %{__struct__: Lumis.HTMLElement, open_tag: "<div>", close_tag: "</div>"}
             }}
        }
      }

      assert %{engine: :lumis, opts: %{rainbow_brackets: true, formatter: {:html_inline, opts}}} =
               MDExNative.SyntaxHighlight.legacy(wire)

      assert opts[:theme] == "dracula"
      assert opts[:pre_attrs] == [{"id", "x"}]
      assert opts[:highlight_lines] == %{lines: [1, 3..9//2], style: "color: red", class: nil}
      assert opts[:header] == %{open_tag: "<div>", close_tag: "</div>"}

      assert %{opts: %{formatter: {:html_inline, opts}}} =
               MDExNative.SyntaxHighlight.legacy(
                 put_in(wire, [:opts, :formatter], {:html_inline, %{theme: {:theme, theme}}})
               )

      assert opts == [theme: theme]
    end

    test "keeps a linked formatter's highlight lines without a style" do
      wire = %{
        formatter:
          {:html_linked,
           %{
             highlight_lines: %{
               __struct__: Lumis.HTMLLinkedHighlightLines,
               lines: [{:single, 2}],
               class: "l-highlighted"
             }
           }}
      }

      assert %{formatter: {:html_linked, [highlight_lines: highlight_lines]}} =
               MDExNative.SyntaxHighlight.legacy(wire)

      assert highlight_lines == %{lines: [2], class: "l-highlighted"}
    end

    test "reads multi-theme ids and a terminal background" do
      theme = %{__struct__: Lumis.Theme, name: "github_light"}

      assert %{opts: %{formatter: {:html_multi_themes, [themes: [light: ^theme]]}}} =
               MDExNative.SyntaxHighlight.legacy(%{
                 opts: %{formatter: {:html_multi_themes, %{themes: %{"light" => theme}}}}
               })

      assert %{opts: %{formatter: {:terminal, [background: "#ffffff"]}}} =
               MDExNative.SyntaxHighlight.legacy(%{
                 opts: %{formatter: {:terminal, %{background: {:string, "#ffffff"}}}}
               })
    end

    test "reads the wire format inside a keyword :syntax_highlight too" do
      wire = %{
        formatter: {:html_inline, %{theme: {:string, "dracula"}, pre_attrs: [{"id", "x"}]}}
      }

      options = MDExNative.SyntaxHighlight.legacy(%{engine: :lumis, opts: wire})
      assert %{opts: %{formatter: {:html_inline, opts}}} = options
      assert Enum.sort(opts) == [pre_attrs: [{"id", "x"}], theme: "dracula"]
    end

    test "leaves options in the shape a caller writes alone" do
      options = %{engine: :syntect, opts: %{theme: "Catppuccin Macchiato"}}
      assert MDExNative.SyntaxHighlight.legacy(options) == options
    end
  end

  @spec valid_sanitize_options() :: StreamData.t(keyword())
  defp valid_sanitize_options do
    names = member_of(~w(a p span code div pre x-y h1 img section))
    attributes = member_of(~w(class style href title data-k id rel src))
    values = string(:alphanumeric, max_length: 4)

    fixed_map(%{
      add_tags: list_of(names, max_length: 3),
      rm_tags: list_of(names, max_length: 2),
      add_tag_attributes: map_of(names, list_of(attributes, max_length: 2), max_length: 2),
      add_generic_attributes: list_of(attributes, max_length: 2),
      set_tag_attribute_value:
        map_of(names, map_of(attributes, values, length: 1), max_length: 2),
      add_allowed_classes: map_of(names, list_of(values, max_length: 2), max_length: 2),
      add_clean_content_tags: list_of(member_of(~w(x-y section)), max_length: 1),
      link_rel: one_of([constant(nil), constant("noopener")]),
      strip_comments: boolean(),
      id_prefix: one_of([constant(nil), constant("u-")]),
      url_relative:
        one_of([
          constant(:deny),
          constant(:passthrough),
          constant({:rewrite_with_base, "https://e.x/"}),
          constant({:rewrite_with_root, {"https://e.x/", "d/"}})
        ]),
      filter_style_properties: one_of([constant(nil), constant(["color"])])
    })
    |> map(&Map.to_list/1)
    |> filter(&match?({:ok, _sanitize}, MDEx.Options.validate_sanitize(&1)))
  end
end
