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
  alias MDEx.Math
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

  for {name, url} <- [
        {"a lowercase javascript:", "javascript:malicious"},
        {"a capitalized Javascript:", "Javascript:malicious"},
        {"a lowercase data:", "data:malicious"},
        {"a capitalized Data:", "Data:malicious"},
        {"a lowercase vbscript:", "vbscript:malicious"},
        {"an uppercase FILE:", "FILE:malicious"}
      ] do
    @url url

    test "dangerous_url? is true for #{name} URL" do
      assert MDExNative.dangerous_url?(@url)
    end
  end

  for {name, url} <- [
        {"a data:image/png", "data:image/png/x"},
        {"a data:image/gif", "data:image/gif/x"},
        {"a data:image/jpeg", "data:image/jpeg/x"},
        {"a data:image/webp", "data:image/webp/x"},
        {"an https:", "https://elixir-lang.org"}
      ] do
    @url url

    test "dangerous_url? is false for #{name} URL" do
      refute MDExNative.dangerous_url?(@url)
    end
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
    @comments_markdown "a %%inline <secret>%% b\n\n%%\nblock **secret**\n%%\n"
    @unclosed_comment_markdown "%%\nunfinished"

    test "parse_document keeps inline and block comments with their source positions" do
      document = MDExNative.parse_document!(@comments_markdown, @options)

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
    end

    test "to_html omits the comments of Markdown" do
      assert MDExNative.to_html!(@comments_markdown, @options) == "<p>a  b</p>"
    end

    test "to_html omits the comments of the AST" do
      document = MDExNative.parse_document!(@comments_markdown, @options)

      assert MDExNative.to_html!(document, @options) == "<p>a  b</p>"
    end

    test "to_markdown writes the comments of the AST back" do
      document = MDExNative.parse_document!(@comments_markdown, @options)

      assert MDExNative.to_markdown!(document, @options) ==
               String.trim_trailing(@comments_markdown, "\n")
    end

    test "to_xml writes inline and block comments" do
      xml = MDExNative.to_xml!(@comments_markdown, @options)
      assert xml =~ ~s(<comment xml:space="preserve">inline &lt;secret&gt;</comment>)
      assert xml =~ "block **secret**"
    end

    test "to_xml of the AST matches to_xml of the Markdown with comments" do
      document = MDExNative.parse_document!(@comments_markdown, @options)
      xml = MDExNative.to_xml!(@comments_markdown, @options)

      assert MDExNative.to_xml!(document, @options) == xml
    end

    test "parse_document keeps an unclosed block comment open" do
      document = MDExNative.parse_document!(@unclosed_comment_markdown, @options)

      assert %{nodes: [%MultilineComment{closed: false, literal: "\nunfinished"}]} =
               document
    end

    test "to_markdown writes an unclosed block comment without adding a closing delimiter" do
      document = MDExNative.parse_document!(@unclosed_comment_markdown, @options)

      assert MDExNative.to_markdown!(document, @options) == @unclosed_comment_markdown
    end

    test "to_html omits an unclosed block comment" do
      document = MDExNative.parse_document!(@unclosed_comment_markdown, @options)

      assert MDExNative.to_html!(document, @options) == ""
    end

    test "leaves comment syntax as text by default" do
      assert MDExNative.to_html!("a %%hidden%% b") == "<p>a %%hidden%% b</p>"
    end

    test "leaves comment syntax as text with ofm_comments: false" do
      assert MDExNative.to_html!("a %%hidden%% b",
               extension: [ofm_comments: false]
             ) ==
               "<p>a %%hidden%% b</p>"
    end

    test "leaves comment syntax in code alone" do
      assert MDExNative.to_html!("`%%inline%%`\n\n```\n%%block%%\n```", @options) ==
               "<p><code>%%inline%%</code></p>\n<pre><code>%%block%%\n</code></pre>"
    end
  end

  describe "Obsidian callouts" do
    @options [extension: [ofm_callouts: true]]

    @callouts (for {marker, fold} <- [{"", :none}, {"+", :expanded}, {"-", :collapsed}] do
                 markdown = "> [!My Type|a&b]#{marker} **Title**\n> Body\n>\n> - item\n"

                 html =
                   ~s(<div class="callout" data-callout="my-type" data-callout-metadata="a&amp;b" data-callout-fold="#{fold}">\n) <>
                     "<div class=\"callout-title\">\n<strong>Title</strong>\n</div>\n" <>
                     "<div class=\"callout-content\">\n<p>Body</p>\n<ul>\n<li>item</li>\n</ul>\n</div>\n</div>"

                 {marker, fold, markdown, html}
               end)

    @callout_markdown "> [!note]\n> Body"

    for {marker, fold, markdown, html} <- @callouts do
      @marker marker
      @fold fold
      @callout_fold_markdown markdown
      @callout_fold_html html

      test "parse_document reads the type, metadata, Markdown title, nested body nodes and fold of the #{fold} fold state" do
        document = MDExNative.parse_document!(@callout_fold_markdown, @options)

        assert %{
                 nodes: [
                   %Callout{
                     callout_type: "my-type",
                     metadata: "a&b",
                     fold: @fold,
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
      end

      test "to_html renders the callout of the #{fold} fold state from Markdown" do
        assert MDExNative.to_html!(@callout_fold_markdown, @options) == @callout_fold_html
      end

      test "to_html renders the callout of the #{fold} fold state from the AST" do
        document = MDExNative.parse_document!(@callout_fold_markdown, @options)

        assert MDExNative.to_html!(document, @options) == @callout_fold_html
      end

      test "to_xml writes the type, metadata, fold and title of the #{fold} fold state" do
        xml = MDExNative.to_xml!(@callout_fold_markdown, @options)
        assert xml =~ ~s(<callout type="my-type" metadata="a&amp;b" fold="#{@fold}">)
        assert xml =~ "<callout_title>"
      end

      test "to_xml of the AST matches to_xml of the Markdown for the #{fold} fold state" do
        document = MDExNative.parse_document!(@callout_fold_markdown, @options)
        xml = MDExNative.to_xml!(@callout_fold_markdown, @options)

        assert MDExNative.to_xml!(document, @options) == xml
      end

      test "to_markdown writes the type, metadata, fold marker and title of the #{fold} fold state" do
        document = MDExNative.parse_document!(@callout_fold_markdown, @options)
        commonmark = MDExNative.to_markdown!(document, @options)

        assert commonmark =~ "> [!my-type|a&b]#{@marker} **Title**"
      end

      test "the Markdown to_markdown writes renders the same HTML for the #{fold} fold state" do
        document = MDExNative.parse_document!(@callout_fold_markdown, @options)
        commonmark = MDExNative.to_markdown!(document, @options)

        assert MDExNative.to_html!(commonmark, @options) == @callout_fold_html
      end
    end

    test "parse_document reads a callout as a block quote by default" do
      assert %{nodes: [%MDEx.BlockQuote{}]} =
               MDExNative.parse_document!(@callout_markdown)
    end

    test "parse_document reads a callout without metadata, fold or title" do
      assert %{nodes: [%Callout{metadata: nil, fold: :none, nodes: [%Paragraph{}]}]} =
               MDExNative.parse_document!(@callout_markdown, @options)
    end

    test "to_html gives a callout without a title the name of its type" do
      html = MDExNative.to_html!(@callout_markdown, @options)
      assert html =~ ~s(<div class="callout-title">Note</div>)
    end

    test "to_html renders a callout instead of an alert when alerts is also enabled" do
      html = MDExNative.to_html!(@callout_markdown, @options)
      both = [extension: [ofm_callouts: true, alerts: true]]

      assert MDExNative.to_html!(@callout_markdown, both) == html
    end

    test "parse_document reads a marker with a title on its line as an alert when alerts is also enabled" do
      both = [extension: [ofm_callouts: true, alerts: true]]

      assert %{nodes: [%MDEx.Alert{title: "Title"}]} =
               MDExNative.parse_document!("> [!note]Title\n> Body", both)
    end
  end

  describe "Obsidian block IDs" do
    @options [extension: [ofm_block_ids: true]]
    @block_ids_markdown "Some paragraph ^abc-1\n\n- item ^Up\n"
    @block_ids_html ~s(<p id="^abc-1">Some paragraph </p>\n<ul>\n<li id="^Up">item </li>\n</ul>)

    test "parse_document places a block ID at the end of the block it labels" do
      document = MDExNative.parse_document!(@block_ids_markdown, @options)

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
    end

    test "to_html renders a block ID of Markdown as the id of the block it labels" do
      assert MDExNative.to_html!(@block_ids_markdown, @options) == @block_ids_html
    end

    test "to_html renders a block ID of the AST as the id of the block it labels" do
      document = MDExNative.parse_document!(@block_ids_markdown, @options)

      assert MDExNative.to_html!(document, @options) == @block_ids_html
    end

    test "to_markdown writes the block IDs of the AST back" do
      document = MDExNative.parse_document!(@block_ids_markdown, @options)

      assert MDExNative.to_markdown!(document, @options) ==
               String.trim_trailing(@block_ids_markdown, "\n")
    end

    test "to_xml writes a block ID as a block_id element" do
      document = MDExNative.parse_document!(@block_ids_markdown, @options)

      assert MDExNative.to_xml!(document, @options) =~
               ~s(<block_id name="abc-1" />)
    end

    test "to_html leaves block ID syntax as text by default" do
      assert MDExNative.to_html!(@block_ids_markdown) ==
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

    test "to_html renders the head, the spans and the foot of Markdown without column widths" do
      html = MDExNative.to_html!(@grid_table, @options)

      assert html =~
               ~s(<thead>\n<tr>\n<th align="left">a</th>\n<th align="right">b</th>\n</tr>\n</thead>)

      assert html =~ ~s(<td rowspan="2" align="right">d\nd\nd</td>)
      assert html =~ ~s(<tfoot>\n<tr>\n<td colspan="2" align="left">f</td>\n</tr>\n</tfoot>)
      refute html =~ "<colgroup>"
    end

    test "to_html of the AST matches to_html of the Markdown" do
      document = MDExNative.parse_document!(@grid_table, @options)
      html = MDExNative.to_html!(@grid_table, @options)

      assert MDExNative.to_html!(document, @options) == html
    end

    test "the Markdown to_markdown writes renders the same HTML" do
      document = MDExNative.parse_document!(@grid_table, @options)
      html = MDExNative.to_html!(@grid_table, @options)

      commonmark = MDExNative.to_markdown!(document, @options)
      assert MDExNative.to_html!(commonmark, @options) == html
    end

    test "writes column widths in percent with grid_table_widths" do
      assert MDExNative.to_html!(@grid_table,
               extension: [grid_table: true],
               render: [grid_table_widths: true]
             ) =~
               ~s(<colgroup>\n<col style="width:33.33%" />\n<col style="width:66.67%" />\n</colgroup>)
    end

    test "writes column widths in ch with grid_table_width_unit: :ch" do
      assert MDExNative.to_html!(@grid_table,
               extension: [grid_table: true],
               render: [grid_table_widths: true, grid_table_width_unit: :ch]
             ) =~
               ~s(<colgroup>\n<col style="width:3ch" />\n<col style="width:6ch" />\n</colgroup>)
    end

    test "grid_table_width_unit: :percent is the default unit" do
      assert MDExNative.to_html!(@grid_table,
               extension: [grid_table: true],
               render: [grid_table_widths: true, grid_table_width_unit: :percent]
             ) ==
               MDExNative.to_html!(@grid_table,
                 extension: [grid_table: true],
                 render: [grid_table_widths: true]
               )
    end

    test "grid_table_width_unit writes no column widths without grid_table_widths" do
      refute MDExNative.to_html!(@grid_table,
               extension: [grid_table: true],
               render: [grid_table_width_unit: :ch]
             ) =~ "<colgroup>"
    end

    test "is opt-in" do
      assert MDExNative.to_html!(@grid_table) =~ "<p>+---+------+\n"
    end
  end

  describe "link reference definitions" do
    @markdown "[Foo  Bar]: https://x.com \"T\"\n\n[foo bar]\n"
    @nested_definitions_markdown "> [a\\]b]: /u 'q\"t'\n\n- [c]: /v\n"
    @built_definitions_document %{
      sourcepos: %MDEx.Sourcepos{},
      nodes: [
        %LinkReferenceDefinition{label: "  Foo\n  Bar ", url: "/new", title: "T"},
        %Paragraph{
          nodes: [%Link{url: "/old", title: "", nodes: [%Text{literal: "foo bar"}]}]
        }
      ]
    }

    test "are consumed by default" do
      assert %{nodes: [%Paragraph{}]} = MDExNative.parse_document!(@markdown)
    end

    test "stay in the AST with leave_link_reference_definitions" do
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
    end

    test "that stay in the AST resolve their links in to_html" do
      options = [parse: [leave_link_reference_definitions: true]]
      document = MDExNative.parse_document!(@markdown, options)

      assert MDExNative.to_html!(document, options) ==
               ~s(<p><a href="https://x.com" title="T">foo bar</a></p>)
    end

    test "that stay in the AST are written back by to_markdown with their resolved links" do
      options = [parse: [leave_link_reference_definitions: true]]
      document = MDExNative.parse_document!(@markdown, options)

      assert MDExNative.to_markdown!(document, options) ==
               ~s{[Foo Bar]: https://x.com "T"\n\n[foo bar](https://x.com "T")}
    end

    test "stay in block quotes and list items with the label as written" do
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
             } = MDExNative.parse_document!(@nested_definitions_markdown, options)
    end

    test "in block quotes and list items are written back by to_markdown with the label as written" do
      options = [parse: [leave_link_reference_definitions: true]]
      document = MDExNative.parse_document!(@nested_definitions_markdown, options)

      assert MDExNative.to_markdown!(document, options) ==
               ~s(> [a\\]b]: /u "q\\"t"\n\n- [c]: /v)
    end

    test "built in Elixir leave the resolved links of to_html alone" do
      assert MDExNative.to_html!(@built_definitions_document) ==
               ~s(<p><a href="/old">foo bar</a></p>)
    end

    test "built in Elixir write a normalized label and leave resolved links alone in to_markdown" do
      assert MDExNative.to_markdown!(@built_definitions_document) ==
               ~s{[Foo Bar]: /new "T"\n\n[foo bar](/old)}
    end

    test "built in Elixir write a normalized label in to_xml" do
      assert MDExNative.to_xml!(@built_definitions_document) =~
               ~s(<link_reference_definition label="Foo Bar" destination="/new" title="T" />)
    end
  end

  describe "math blocks" do
    @options [extension: [math_dollars: true, math_dollars_block: true]]

    @math_markdown "$$\nx = *1*\n\ny\n$$\n"
    @math_html ~s(<div data-math-style="display">\nx = *1*\n\ny\n</div>)

    test "parse lines between $$ fences as display math" do
      document = MDExNative.parse_document!(@math_markdown, @options)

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
    end

    test "render from Markdown as display math in to_html" do
      assert MDExNative.to_html!(@math_markdown, @options) == @math_html
    end

    test "render from the AST as display math in to_html" do
      document = MDExNative.parse_document!(@math_markdown, @options)

      assert MDExNative.to_html!(document, @options) == @math_html
    end

    test "are written back between $$ fences by to_markdown" do
      document = MDExNative.parse_document!(@math_markdown, @options)

      assert MDExNative.to_markdown!(document, @options) ==
               String.trim_trailing(@math_markdown, "\n")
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

  describe "ignore_empty_links" do
    @empty_link "[](https://example.com)"

    test "leave an empty link as text with parse: [ignore_empty_links: true]" do
      refute MDExNative.to_html!(@empty_link, parse: [ignore_empty_links: true]) =~ "<a "
    end

    test "leave an empty link as text with the deprecated render: [ignore_empty_links: true]" do
      refute MDExNative.to_html!(@empty_link, render: [ignore_empty_links: true]) =~ "<a "
    end

    test "render an empty link by default" do
      assert MDExNative.to_html!(@empty_link) =~ "<a "
    end
  end

  describe "LaTeX math" do
    @latex_options [extension: [math_dollars: true, math_latex: true]]

    test "mark inline math in \\( \\) delimiters as latex" do
      assert %{nodes: [%Paragraph{nodes: [%Math{literal: "y", latex: true}]}]} =
               MDExNative.parse_document!("\\(y\\)", @latex_options)
    end

    test "leave inline math in dollar delimiters as not latex" do
      assert %{nodes: [%Paragraph{nodes: [%Math{literal: "y", latex: false}]}]} =
               MDExNative.parse_document!("$y$", @latex_options)
    end

    test "are written back in \\( \\) delimiters by to_markdown" do
      document = MDExNative.parse_document!("\\(y\\)", @latex_options)

      assert MDExNative.to_markdown!(document, @latex_options) == "\\(y\\)"
    end

    @latex_block_options [extension: [math_latex: true, math_latex_block: true]]
    @latex_block_markdown "\\[\nx = *1*\n\\]\n"

    test "parse lines between \\[ and \\] as a display math block marked latex" do
      assert %{nodes: [%MathBlock{literal: "x = *1*\n", closed: true, latex: true}]} =
               MDExNative.parse_document!(@latex_block_markdown, @latex_block_options)
    end

    test "mark a $$ block as not latex" do
      assert %{nodes: [%MathBlock{latex: false}]} =
               MDExNative.parse_document!("$$\nx\n$$\n",
                 extension: [math_dollars: true, math_dollars_block: true, math_latex: true]
               )
    end

    test "write a latex block back between \\[ and \\] by to_markdown" do
      document = MDExNative.parse_document!(@latex_block_markdown, @latex_block_options)

      assert MDExNative.to_markdown!(document, @latex_block_options) ==
               String.trim_trailing(@latex_block_markdown, "\n")
    end

    test "need math_latex_block for \\[ and \\] on their own lines" do
      assert %{nodes: [%Paragraph{}]} =
               MDExNative.parse_document!(@latex_block_markdown, extension: [math_latex: true])
    end
  end

  describe "nested documents" do
    setup do
      paragraph = %MDEx.Paragraph{nodes: [%MDEx.Text{literal: "inner"}]}
      heading = %MDEx.Heading{level: 1, nodes: [%MDEx.Text{literal: "t"}]}
      nested = %{__struct__: MDEx.Document, nodes: [paragraph], sourcepos: %MDEx.Sourcepos{}}
      document = %{nodes: [heading, nested], sourcepos: %MDEx.Sourcepos{}}
      bare = %{document | nodes: [heading, %{nodes: [paragraph], sourcepos: %MDEx.Sourcepos{}}]}

      %{document: document, bare: bare}
    end

    test "to_html renders a nested MDEx.Document in place of it", %{document: document} do
      assert MDExNative.to_html(document, []) == {:ok, "<h1>t</h1>\n<p>inner</p>"}
    end

    test "to_markdown renders a nested MDEx.Document in place of it", %{document: document} do
      assert MDExNative.to_markdown(document, []) == {:ok, "# t\n\ninner"}
    end

    test "to_xml writes a nested MDEx.Document as a nested document element", %{
      document: document
    } do
      assert MDExNative.to_xml(document, []) ==
               {:ok,
                "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE document SYSTEM \"CommonMark.dtd\">\n<document xmlns=\"http://commonmark.org/xml/1.0\">\n  <heading level=\"1\">\n    <text xml:space=\"preserve\">t</text>\n  </heading>\n  <document xmlns=\"http://commonmark.org/xml/1.0\">\n    <paragraph>\n      <text xml:space=\"preserve\">inner</text>\n    </paragraph>\n  </document>\n</document>"}
    end

    test "to_html of a nested bare map returns DecodeError", %{bare: bare} do
      assert {:error, %MDEx.DecodeError{}} = MDExNative.to_html(bare, [])
    end

    test "to_xml of a nested bare map returns DecodeError", %{bare: bare} do
      assert {:error, %MDEx.DecodeError{}} = MDExNative.to_xml(bare, [])
    end

    test "to_markdown of a nested bare map returns DecodeError", %{bare: bare} do
      assert {:error, %MDEx.DecodeError{}} = MDExNative.to_markdown(bare, [])
    end
  end

  describe "invalid input" do
    @render_functions [
      {"to_html", &MDExNative.to_html/2},
      {"to_xml", &MDExNative.to_xml/2},
      {"to_markdown", &MDExNative.to_markdown/2}
    ]

    @undecodable_roots [
      {"a heading of level -1",
       %{
         sourcepos: %MDEx.Sourcepos{},
         nodes: [%Heading{nodes: [%Text{literal: "x"}], level: -1}]
       }},
      {"a root without a sourcepos", %{nodes: [%Paragraph{nodes: [%Text{literal: "x"}]}]}}
    ]

    @wrapped_heading %Heading{level: 1, nodes: [%Text{literal: "Hi"}]}
    @wrapped_paragraph %Paragraph{nodes: [%Text{literal: "text"}]}

    @wrapped_sources [
      {"a node", @wrapped_heading},
      {"a list of nodes", [@wrapped_heading, @wrapped_paragraph]},
      {"a text node", %Text{literal: "a"}}
    ]

    @wrapped_options [
      {"without options", []},
      {"with render.sourcepos", [render: [sourcepos: true]]}
    ]

    test "parse_document returns an error for Markdown that isn't valid UTF-8" do
      assert {:error, %MDEx.InvalidInputError{}} = MDExNative.parse_document(<<255, ?a>>, [])
    end

    test "to_html returns an error for Markdown that isn't valid UTF-8" do
      assert {:error, %MDEx.InvalidInputError{}} = MDExNative.to_html(<<255, ?a>>, [])
    end

    test "to_xml returns an error for Markdown that isn't valid UTF-8" do
      assert {:error, %MDEx.InvalidInputError{}} = MDExNative.to_xml(<<255, ?a>>, [])
    end

    for {fun_name, fun} <- @render_functions,
        {root_name, root} <- @undecodable_roots do
      @fun fun
      @root root

      test "#{fun_name} returns an error for a document it cannot decode: #{root_name}" do
        assert {:error, %MDEx.DecodeError{}} = @fun.(@root, [])
      end
    end

    for {source_name, source} <- @wrapped_sources,
        {fun_name, fun} <- @render_functions,
        {options_name, options} <- @wrapped_options do
      @source source
      @fun fun
      @wrapped_option_set options

      test "#{fun_name} renders #{source_name} #{options_name} as a document that holds it" do
        document = %{nodes: List.wrap(@source), sourcepos: %MDEx.Sourcepos{}}

        assert @fun.(@source, @wrapped_option_set) == @fun.(document, @wrapped_option_set)
      end
    end

    test "to_html without options renders a node as a document that holds it" do
      heading = %Heading{level: 1, nodes: [%Text{literal: "Hi"}]}

      assert MDExNative.to_html(heading) == {:ok, "<h1>Hi</h1>"}
    end

    for {fun_name, fun} <- @render_functions,
        {source_name, source} <- [{"an empty list", []}, {"a struct that is not a node", %URI{}}] do
      @fun fun
      @source source

      test "#{fun_name} returns InvalidInputError for #{source_name}" do
        source = @source

        assert {:error, %MDEx.InvalidInputError{reason: :invalid_type, found: ^source}} =
                 @fun.(source, [])
      end
    end

    test "to_html returns InvalidInputError for a list whose first element is a list of nodes" do
      source = [[%Text{literal: "a"}]]

      assert {:error, %MDEx.InvalidInputError{reason: :invalid_type, found: ^source}} =
               MDExNative.to_html(source)
    end

    test "to_html returns DecodeError for a map that is not a node" do
      assert {:error, %MDEx.DecodeError{}} = MDExNative.to_html(%{a: 1}, [])
    end

    test "to_xml returns DecodeError for a map that is not a node" do
      assert {:error, %MDEx.DecodeError{}} = MDExNative.to_xml(%{a: 1}, [])
    end

    test "to_markdown returns DecodeError for a map that is not a node" do
      assert {:error, %MDEx.DecodeError{}} = MDExNative.to_markdown(%{a: 1}, [])
    end
  end

  describe "a source of the wrong type and invalid options" do
    setup do
      {:ok, document} = MDExNative.parse_document("# Hi")

      %{document: document}
    end

    test "parse_document of a document returns InvalidInputError", %{document: document} do
      assert {:error, %MDEx.InvalidInputError{reason: :invalid_type, found: ^document}} =
               MDExNative.parse_document(document, [])
    end

    test "to_html of an integer returns InvalidInputError" do
      assert {:error, %MDEx.InvalidInputError{reason: :invalid_type, found: 123}} =
               MDExNative.to_html(123, [])
    end

    test "to_xml of nil returns InvalidInputError" do
      assert {:error, %MDEx.InvalidInputError{reason: :invalid_type, found: nil}} =
               MDExNative.to_xml(nil, [])
    end

    test "to_markdown of Markdown returns InvalidInputError" do
      assert {:error, %MDEx.InvalidInputError{reason: :invalid_type, found: "# Hi"}} =
               MDExNative.to_markdown("# Hi", [])
    end

    test "parse_document with an unknown extension option returns NimbleOptions.ValidationError" do
      assert {:error, %NimbleOptions.ValidationError{}} =
               MDExNative.parse_document("# Hi", extension: [nope: true])
    end

    test "to_html with options that are not a keyword list returns NimbleOptions.ValidationError" do
      assert {:error, %NimbleOptions.ValidationError{}} = MDExNative.to_html("# Hi", :x)
    end

    test "to_xml of an integer with an invalid render option returns NimbleOptions.ValidationError" do
      assert {:error, %NimbleOptions.ValidationError{}} =
               MDExNative.to_xml(123, render: [unsafe: 1])
    end

    test "to_markdown with an unknown top-level option returns NimbleOptions.ValidationError",
         %{document: document} do
      assert {:error, %NimbleOptions.ValidationError{}} =
               MDExNative.to_markdown(document, nope: true)
    end

    test "validate_options with an unknown extension option returns NimbleOptions.ValidationError" do
      assert {:error, %NimbleOptions.ValidationError{}} =
               MDExNative.validate_options(extension: [nope: true])
    end

    test "parse_document! of a document raises the error parse_document returns", %{
      document: document
    } do
      {:error, exception} = MDExNative.parse_document(document, [])

      assert_raise exception.__struct__, Exception.message(exception), fn ->
        MDExNative.parse_document!(document, [])
      end
    end

    test "to_html! of an integer raises the error to_html returns" do
      {:error, exception} = MDExNative.to_html(123, [])

      assert_raise exception.__struct__, Exception.message(exception), fn ->
        MDExNative.to_html!(123, [])
      end
    end

    test "to_xml! of nil raises the error to_xml returns" do
      {:error, exception} = MDExNative.to_xml(nil, [])

      assert_raise exception.__struct__, Exception.message(exception), fn ->
        MDExNative.to_xml!(nil, [])
      end
    end

    test "to_markdown! of Markdown raises the error to_markdown returns" do
      {:error, exception} = MDExNative.to_markdown("# Hi", [])

      assert_raise exception.__struct__, Exception.message(exception), fn ->
        MDExNative.to_markdown!("# Hi", [])
      end
    end

    test "parse_document! with an unknown extension option raises the error parse_document returns" do
      {:error, exception} = MDExNative.parse_document("# Hi", extension: [nope: true])

      assert_raise exception.__struct__, Exception.message(exception), fn ->
        MDExNative.parse_document!("# Hi", extension: [nope: true])
      end
    end

    test "to_html! with options that are not a keyword list raises the error to_html returns" do
      {:error, exception} = MDExNative.to_html("# Hi", :x)

      assert_raise exception.__struct__, Exception.message(exception), fn ->
        MDExNative.to_html!("# Hi", :x)
      end
    end

    test "to_xml! of an integer with an invalid render option raises the error to_xml returns" do
      {:error, exception} = MDExNative.to_xml(123, render: [unsafe: 1])

      assert_raise exception.__struct__, Exception.message(exception), fn ->
        MDExNative.to_xml!(123, render: [unsafe: 1])
      end
    end

    test "to_markdown! with an unknown top-level option raises the error to_markdown returns", %{
      document: document
    } do
      {:error, exception} = MDExNative.to_markdown(document, nope: true)

      assert_raise exception.__struct__, Exception.message(exception), fn ->
        MDExNative.to_markdown!(document, nope: true)
      end
    end

    test "validate_options! with an unknown extension option raises the error validate_options returns" do
      {:error, exception} = MDExNative.validate_options(extension: [nope: true])

      assert_raise exception.__struct__, Exception.message(exception), fn ->
        MDExNative.validate_options!(extension: [nope: true])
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
    for level <- 1..6 do
      @level level

      test "renders level #{level}" do
        document = %{
          sourcepos: %MDEx.Sourcepos{},
          nodes: [%Heading{nodes: [%Text{literal: "x"}], level: @level}]
        }

        assert MDExNative.to_html!(document) == "<h#{@level}>x</h#{@level}>"
      end
    end

    for level <- [0, 7, 300, -1] do
      @level level

      test "rejects level #{level} instead of truncating it" do
        document = %{
          sourcepos: %MDEx.Sourcepos{},
          nodes: [%Heading{nodes: [%Text{literal: "x"}], level: @level}]
        }

        assert {:error, %MDEx.DecodeError{}} =
                 MDExNative.to_html(document)
      end
    end
  end

  describe "parse time limit" do
    @slow_markdown String.duplicate("a *b* [c](d) ", 50_000)

    test "parse_document past its time limit returns an error without partial output" do
      assert {:error, %MDEx.ParseTimeExceededError{parse_time: 1} = error} =
               MDExNative.parse_document(@slow_markdown, budget: [parse_time: 1])

      assert Exception.message(error) == "Markdown parsing exceeded its 1 ms time limit"
    end

    test "to_html past its time limit returns an error without partial output" do
      assert {:error, %MDEx.ParseTimeExceededError{parse_time: 1} = error} =
               MDExNative.to_html(@slow_markdown, budget: [parse_time: 1])

      assert Exception.message(error) == "Markdown parsing exceeded its 1 ms time limit"
    end

    test "to_xml past its time limit returns an error without partial output" do
      assert {:error, %MDEx.ParseTimeExceededError{parse_time: 1} = error} =
               MDExNative.to_xml(@slow_markdown, budget: [parse_time: 1])

      assert Exception.message(error) == "Markdown parsing exceeded its 1 ms time limit"
    end

    test "parse_document! raises for a parse past its time limit" do
      assert_raise MDEx.ParseTimeExceededError, fn ->
        MDExNative.parse_document!(@slow_markdown, budget: [parse_time: 1])
      end
    end

    test "to_html! raises for a parse past its time limit" do
      assert_raise MDEx.ParseTimeExceededError, fn ->
        MDExNative.to_html!(@slow_markdown, budget: [parse_time: 1])
      end
    end

    test "to_xml! raises for a parse past its time limit" do
      assert_raise MDEx.ParseTimeExceededError, fn ->
        MDExNative.to_xml!(@slow_markdown, budget: [parse_time: 1])
      end
    end

    test "parse_time: 0 leaves the output unchanged" do
      {:ok, html} = MDExNative.to_html(@slow_markdown)

      assert MDExNative.to_html(@slow_markdown, budget: [parse_time: 0]) == {:ok, html}
    end

    test "a generous parse_time leaves the output unchanged" do
      {:ok, html} = MDExNative.to_html(@slow_markdown)

      assert MDExNative.to_html(@slow_markdown, budget: [parse_time: 60_000]) == {:ok, html}
    end

    test "parse_time: nil leaves the output unchanged" do
      {:ok, html} = MDExNative.to_html(@slow_markdown)

      assert MDExNative.to_html(@slow_markdown, budget: [parse_time: nil]) == {:ok, html}
    end

    test "budget: nil leaves the output unchanged" do
      {:ok, html} = MDExNative.to_html(@slow_markdown)

      assert MDExNative.to_html(@slow_markdown, budget: nil) == {:ok, html}
    end

    test "rejects a negative parse time" do
      assert {:error, %NimbleOptions.ValidationError{keys_path: [:budget], key: :parse_time}} =
               MDExNative.to_html("# Hi", budget: [parse_time: -1])
    end

    test "rejects a float parse time" do
      assert {:error, %NimbleOptions.ValidationError{keys_path: [:budget], key: :parse_time}} =
               MDExNative.to_html("# Hi", budget: [parse_time: 1.5])
    end

    test "rejects a string parse time" do
      assert {:error, %NimbleOptions.ValidationError{keys_path: [:budget], key: :parse_time}} =
               MDExNative.to_html("# Hi", budget: [parse_time: "1000"])
    end

    test "rejects an integer budget" do
      assert {:error, %NimbleOptions.ValidationError{key: :budget}} =
               MDExNative.to_html("# Hi", budget: 1_000)
    end

    test "rejects a string budget" do
      assert {:error, %NimbleOptions.ValidationError{key: :budget}} =
               MDExNative.to_html("# Hi", budget: "1000")
    end

    test "rejects an atom budget" do
      assert {:error, %NimbleOptions.ValidationError{key: :budget}} =
               MDExNative.to_html("# Hi", budget: :fast)
    end
  end

  describe "parse memory limit" do
    @large_markdown String.duplicate("a *b* [c](d) ", 50_000)

    test "parse_document past its memory limit returns an error without partial output" do
      assert {:error, %MDEx.ParseMemoryExceededError{parse_memory: 1_000} = error} =
               MDExNative.parse_document(@large_markdown, budget: [parse_memory: 1_000])

      assert Exception.message(error) ==
               "Markdown parsing exceeded its 1000 byte memory limit"
    end

    test "to_html past its memory limit returns an error without partial output" do
      assert {:error, %MDEx.ParseMemoryExceededError{parse_memory: 1_000} = error} =
               MDExNative.to_html(@large_markdown, budget: [parse_memory: 1_000])

      assert Exception.message(error) ==
               "Markdown parsing exceeded its 1000 byte memory limit"
    end

    test "to_xml past its memory limit returns an error without partial output" do
      assert {:error, %MDEx.ParseMemoryExceededError{parse_memory: 1_000} = error} =
               MDExNative.to_xml(@large_markdown, budget: [parse_memory: 1_000])

      assert Exception.message(error) ==
               "Markdown parsing exceeded its 1000 byte memory limit"
    end

    test "parse_document! raises for a parse past its memory limit" do
      assert_raise MDEx.ParseMemoryExceededError, fn ->
        MDExNative.parse_document!(@large_markdown, budget: [parse_memory: 1_000])
      end
    end

    test "to_html! raises for a parse past its memory limit" do
      assert_raise MDEx.ParseMemoryExceededError, fn ->
        MDExNative.to_html!(@large_markdown, budget: [parse_memory: 1_000])
      end
    end

    test "to_xml! raises for a parse past its memory limit" do
      assert_raise MDEx.ParseMemoryExceededError, fn ->
        MDExNative.to_xml!(@large_markdown, budget: [parse_memory: 1_000])
      end
    end

    test "parse_memory: 0 leaves the output unchanged" do
      {:ok, html} = MDExNative.to_html(@large_markdown)

      assert MDExNative.to_html(@large_markdown, budget: [parse_memory: 0]) ==
               {:ok, html}
    end

    test "a generous parse_memory leaves the output unchanged" do
      {:ok, html} = MDExNative.to_html(@large_markdown)

      assert MDExNative.to_html(@large_markdown, budget: [parse_memory: 1_000_000_000]) ==
               {:ok, html}
    end

    test "parse_memory: nil leaves the output unchanged" do
      {:ok, html} = MDExNative.to_html(@large_markdown)

      assert MDExNative.to_html(@large_markdown, budget: [parse_memory: nil]) ==
               {:ok, html}
    end

    test "reports the memory limit when the parse exceeds only the memory limit" do
      assert {:error, %MDEx.ParseMemoryExceededError{parse_memory: 1_000}} =
               MDExNative.to_html(@large_markdown,
                 budget: [parse_time: 60_000, parse_memory: 1_000]
               )
    end

    test "reports the time limit when the parse exceeds only the time limit" do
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

    test "rejects a negative memory limit" do
      assert {:error, %NimbleOptions.ValidationError{keys_path: [:budget], key: :parse_memory}} =
               MDExNative.to_html("# Hi", budget: [parse_memory: -1])
    end

    test "rejects a float memory limit" do
      assert {:error, %NimbleOptions.ValidationError{keys_path: [:budget], key: :parse_memory}} =
               MDExNative.to_html("# Hi", budget: [parse_memory: 1.5])
    end

    test "rejects a string memory limit" do
      assert {:error, %NimbleOptions.ValidationError{keys_path: [:budget], key: :parse_memory}} =
               MDExNative.to_html("# Hi", budget: [parse_memory: "1000"])
    end
  end

  describe "wikilink embeds" do
    @wikilink_conventions [
      wikilinks_title_after_pipe: "page|Label",
      wikilinks_title_before_pipe: "Label|page"
    ]

    @wikilink_html ~s(<p><a href="page" data-wikilink="true">Label</a> <a href="page" data-wikilink="true">Label</a></p>)

    for {option, target} <- @wikilink_conventions do
      @option option
      @target target

      test "parse_document keeps the embed flag and the label with #{option}" do
        options = [extension: [{@option, true}]]
        markdown = "![[#{@target}]] [[#{@target}]]"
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
      end

      test "to_html renders the embeds of Markdown as links with #{option}" do
        options = [extension: [{@option, true}]]
        markdown = "![[#{@target}]] [[#{@target}]]"

        assert MDExNative.to_html!(markdown, options) == @wikilink_html
      end

      test "to_html renders the embeds of the AST as links with #{option}" do
        options = [extension: [{@option, true}]]
        markdown = "![[#{@target}]] [[#{@target}]]"
        document = MDExNative.parse_document!(markdown, options)

        assert MDExNative.to_html!(document, options) == @wikilink_html
      end

      test "to_markdown writes the embeds back with #{option}" do
        options = [extension: [{@option, true}]]
        markdown = "![[#{@target}]] [[#{@target}]]"
        document = MDExNative.parse_document!(markdown, options)

        assert MDExNative.to_markdown!(document, options) == markdown
      end

      test "to_xml writes the embed flag with #{option}" do
        options = [extension: [{@option, true}]]
        markdown = "![[#{@target}]] [[#{@target}]]"

        xml = MDExNative.to_xml!(markdown, options)
        assert xml =~ ~s(<wikilink destination="page" embed="true">)
        assert xml =~ ~s(<wikilink destination="page" embed="false">)
      end

      test "to_xml of the AST matches to_xml of the Markdown with #{option}" do
        options = [extension: [{@option, true}]]
        markdown = "![[#{@target}]] [[#{@target}]]"
        document = MDExNative.parse_document!(markdown, options)
        xml = MDExNative.to_xml!(markdown, options)

        assert MDExNative.to_xml!(document, options) == xml
      end

      test "wikilinks_ignore_embeds leaves embeds as text with #{option}" do
        markdown = "![[#{@target}]] [[#{@target}]]"
        ignore = [extension: [{@option, true}, {:wikilinks_ignore_embeds, true}]]

        assert MDExNative.to_html!(markdown, ignore) ==
                 ~s(<p>![[#{@target}]] <a href="page" data-wikilink="true">Label</a></p>)
      end
    end
  end

  describe "wide tables" do
    setup do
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

      %{markdown: markdown, options: options, expected: expected}
    end

    test "to_html renders Markdown with correct alignment across rows and separate tables", %{
      markdown: markdown,
      options: options,
      expected: expected
    } do
      assert MDExNative.to_html!(markdown, options) == expected
    end

    test "to_html renders the AST with correct alignment across rows and separate tables", %{
      markdown: markdown,
      options: options,
      expected: expected
    } do
      document = MDExNative.parse_document!(markdown, options)
      assert MDExNative.to_html!(document, options) == expected
    end
  end

  test "renders heading anchors using Comrak 0.54 markup" do
    assert MDExNative.to_html!("# Hello",
             extension: [header_id_prefix: "user-content-"]
           ) ==
             ~s(<h1 id="user-content-hello">Hello) <>
               ~s(<a href="#hello" aria-label="Link to heading 'Hello'" ) <>
               ~s(data-heading-content="Hello" class="anchor"></a></h1>)
  end

  @latex_markdown ~S"Inline \(1 + 2\) and display \[x = y\]"

  test "renders LaTeX-delimited math when math_latex is enabled" do
    assert MDExNative.to_html!(@latex_markdown, extension: [math_latex: true]) ==
             "<p>Inline <span data-math-style=\"inline\">1 + 2</span> and display " <>
               "<span data-math-style=\"display\">x = y</span></p>"
  end

  test "leaves LaTeX-delimited math as text by default" do
    assert MDExNative.to_html!(@latex_markdown) ==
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

  @inline_attributes_markdown "[link](https://example.com){#docs .external rel=nofollow} `code`{.lang} ![i](i.png){width=1}"
  @inline_attributes_extension [inline_code_attributes: true, link_attributes: true]

  test "renders node attributes on links and images when unsafe" do
    assert MDExNative.to_html!(@inline_attributes_markdown,
             extension: @inline_attributes_extension,
             render: [unsafe: true]
           ) ==
             ~s(<p><a href="https://example.com" id="docs" class="external" rel="nofollow">link</a> ) <>
               ~s(<code>code</code> ) <>
               ~s(<img src="i.png" alt="i" width="1" /></p>)
  end

  test "renders no node attributes on links and images by default" do
    assert MDExNative.to_html!(@inline_attributes_markdown,
             extension: @inline_attributes_extension
           ) ==
             ~s(<p><a href="https://example.com">link</a> <code>code</code> <img src="i.png" alt="i" /></p>)
  end

  describe "node attributes on every supported node" do
    @attributes_markdown """
    # Title {#t .c}

    ```rust {#main .n}
    fn main() {}
    ```

    [a](/u "T"){href=/v title=O .x} `c`{.y} ![i](i.png){width=1}
    """

    @attributes_extension [
      header_attributes: true,
      fenced_code_attributes: true,
      inline_code_attributes: true,
      link_attributes: true
    ]

    @attributes_html ~s(<h1 id="t" class="c">Title</h1>\n) <>
                       ~s|<pre class="n" id="main"><code class="language-rust">fn main() {}\n</code></pre>\n| <>
                       ~s(<p><a href="/u" title="T" class="x">a</a> <code class="y">c</code> <img src="i.png" alt="i" width="1" /></p>)

    test "render from Markdown with render.attributes and unsafe" do
      assert MDExNative.to_html!(@attributes_markdown,
               extension: @attributes_extension,
               render: [unsafe: true, attributes: true]
             ) == @attributes_html
    end

    test "render from the AST with render.attributes and unsafe" do
      document =
        MDExNative.parse_document!(@attributes_markdown, extension: @attributes_extension)

      assert MDExNative.to_html!(document, render: [unsafe: true, attributes: true]) ==
               @attributes_html
    end

    test "render only on links and images when unsafe is on without render.attributes" do
      assert MDExNative.to_html!(@attributes_markdown,
               extension: @attributes_extension,
               render: [unsafe: true]
             ) ==
               ~s|<h1>Title</h1>\n<pre><code class="language-rust">fn main() {}\n</code></pre>\n| <>
                 ~s(<p><a href="/u" title="T" class="x">a</a> <code>c</code> <img src="i.png" alt="i" width="1" /></p>)
    end

    test "do not render with render.attributes when unsafe is off" do
      assert MDExNative.to_html!(@attributes_markdown,
               extension: @attributes_extension,
               render: [attributes: true]
             ) ==
               ~s|<h1>Title</h1>\n<pre><code class="language-rust">fn main() {}\n</code></pre>\n| <>
                 ~s(<p><a href="/u" title="T">a</a> <code>c</code> <img src="i.png" alt="i" /></p>)
    end

    test "are written back by to_markdown" do
      document =
        MDExNative.parse_document!(@attributes_markdown, extension: @attributes_extension)

      assert MDExNative.to_markdown!(document, extension: @attributes_extension) ==
               ~s|# Title {#t .c}\n\n```rust {#main .n}\nfn main() {}\n```\n\n| <>
                 ~s|[a](/u "T"){.x href="/v" title=O} `c`{.y} ![i](i.png){width=1}|
    end
  end

  describe "node attributes set on a document" do
    @document_with_attributes %{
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

    test "render without their unsafe keys with unsafe" do
      assert MDExNative.to_html!(@document_with_attributes, render: [unsafe: true]) ==
               ~s(<p><a href="https://example.com" target="_blank">link</a></p>)
    end

    test "render without their unsafe keys with unsafe and render.attributes" do
      assert MDExNative.to_html!(@document_with_attributes,
               render: [unsafe: true, attributes: true]
             ) ==
               ~s(<p><a href="https://example.com" target="_blank">link</a></p>)
    end

    test "do not render by default" do
      assert MDExNative.to_html!(@document_with_attributes) ==
               ~s(<p><a href="https://example.com">link</a></p>)
    end

    test "are written by to_markdown with link_attributes" do
      assert MDExNative.to_markdown!(@document_with_attributes,
               extension: [link_attributes: true]
             ) ==
               "[link](https://example.com){target=_blank}"
    end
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

  test "to_markdown keeps a trailing space before the line ending it drops" do
    greentext = [extension: [greentext: true]]

    assert MDExNative.to_markdown!(MDExNative.parse_document!("> \n", greentext), greentext) ==
             "> "
  end

  test "to_html renders empty Markdown as an empty string" do
    assert MDExNative.to_html!("") == ""
  end

  test "to_markdown renders an empty document as an empty string" do
    assert MDExNative.to_markdown!(MDExNative.parse_document!("")) == ""
  end

  test "to_html of Markdown drops every trailing CR and LF" do
    result = MDExNative.to_html!("a\r\n\r\n")

    refute String.ends_with?(result, ["\r", "\n"])
  end

  test "to_xml of Markdown drops every trailing CR and LF" do
    result = MDExNative.to_xml!("a\r\n\r\n")

    refute String.ends_with?(result, ["\r", "\n"])
  end

  test "to_html of a document drops every trailing CR and LF" do
    document = MDExNative.parse_document!("a\r\n\r\n")
    result = MDExNative.to_html!(document)

    refute String.ends_with?(result, ["\r", "\n"])
  end

  test "to_xml of a document drops every trailing CR and LF" do
    document = MDExNative.parse_document!("a\r\n\r\n")
    result = MDExNative.to_xml!(document)

    refute String.ends_with?(result, ["\r", "\n"])
  end

  test "to_markdown of a document drops every trailing CR and LF" do
    document = MDExNative.parse_document!("a\r\n\r\n")
    result = MDExNative.to_markdown!(document)

    refute String.ends_with?(result, ["\r", "\n"])
  end

  test "to_html returns the rendered string" do
    assert MDExNative.to_html!("**bold**") == "<p><strong>bold</strong></p>"
  end

  test "to_xml returns the rendered string" do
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

  test "to_html renders a parsed document" do
    document = MDExNative.parse_document!("# Hello")

    assert MDExNative.to_html!(document) == "<h1>Hello</h1>"
  end

  test "to_xml renders a parsed document" do
    document = MDExNative.parse_document!("# Hello")

    assert MDExNative.to_xml!(document) =~ ~s(<heading level="1">)
  end

  test "to_markdown renders a parsed document" do
    document = MDExNative.parse_document!("# Hello")

    assert MDExNative.to_markdown!(document) == "# Hello"
  end

  @code_block_document %{
    sourcepos: %MDEx.Sourcepos{},
    nodes: [
      %MDEx.CodeBlock{
        info: "elixir",
        literal: "%{}\n"
      }
    ]
  }

  test "to_html preserves curly braces in the code of a document by default" do
    assert MDExNative.to_html!(@code_block_document) ==
             "<pre><code class=\"language-elixir\">%{}\n</code></pre>"
  end

  test "to_html escapes curly braces in the code of a document when phoenix_heex is enabled" do
    assert MDExNative.to_html!(@code_block_document, extension: [phoenix_heex: true]) ==
             "<pre><code class=\"language-elixir\">%&lbrace;&rbrace;\n</code></pre>"
  end

  @mixed_markdown """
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

  @mixed_options [extension: [tasklist: true, table: true]]

  test "parses a mixed markdown document into the document AST" do
    document = MDExNative.parse_document!(@mixed_markdown, @mixed_options)

    assert document == %{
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
  end

  test "to_html renders a parsed mixed markdown document as the HTML of its Markdown" do
    document = MDExNative.parse_document!(@mixed_markdown, @mixed_options)

    assert MDExNative.to_html!(document, @mixed_options) ==
             MDExNative.to_html!(@mixed_markdown, @mixed_options)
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

    test "to_markdown writes the escaped character back" do
      document = MDExNative.parse_document!(~S(\*escaped\*), @escaped_options)

      assert MDExNative.to_markdown!(document, @escaped_options) ==
               "\\*escaped\\*"
    end

    test "to_xml writes the escaped character inside an escaped element" do
      document = MDExNative.parse_document!(~S(\*escaped\*), @escaped_options)
      xml = MDExNative.to_xml!(document, @escaped_options)

      assert xml =~ ~r{<escaped>\s*<text xml:space="preserve">\*</text>\s*</escaped>}
      refute xml =~ "<escaped />"
    end

    @escaped_document %{
      sourcepos: %MDEx.Sourcepos{},
      nodes: [%Paragraph{nodes: [%Escaped{nodes: [%Text{literal: "*"}]}]}]
    }

    test "to_markdown renders a manually built Escaped node" do
      assert MDExNative.to_markdown!(@escaped_document, @escaped_options) == "\\*"
    end

    test "to_html renders a manually built Escaped node" do
      assert MDExNative.to_html!(@escaped_document, @escaped_options) ==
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

  test "parse_document returns an ok tuple" do
    {:ok, document} = MDExNative.parse_document("# Hi")
    assert %{nodes: [%Heading{}]} = document
  end

  test "to_html returns an ok tuple for Markdown" do
    assert MDExNative.to_html("# Hi") == {:ok, "<h1>Hi</h1>"}
  end

  test "to_xml returns an ok tuple for Markdown" do
    assert {:ok, "<?xml" <> _} = MDExNative.to_xml("# Hi")
  end

  test "to_html returns an ok tuple for a document" do
    {:ok, document} = MDExNative.parse_document("# Hi")

    assert MDExNative.to_html(document) == {:ok, "<h1>Hi</h1>"}
  end

  test "to_xml returns an ok tuple for a document" do
    {:ok, document} = MDExNative.parse_document("# Hi")

    assert {:ok, "<?xml" <> _} = MDExNative.to_xml(document)
  end

  test "to_markdown returns an ok tuple" do
    {:ok, document} = MDExNative.parse_document("# Hi")

    assert MDExNative.to_markdown(document) == {:ok, "# Hi"}
  end

  test "to_html returns an error tuple for Markdown when Lumis is not compiled" do
    options = [syntax_highlight: [engine: :lumis]]

    assert {:error, %MDEx.SyntaxHighlightError{message: message}} =
             MDExNative.to_html(@code_block_markdown, options)

    assert message =~ "is not enabled."
  end

  test "to_html returns an error tuple for Markdown when Syntect is not compiled" do
    options = [syntax_highlight: [engine: :syntect]]

    assert {:error, %MDEx.SyntaxHighlightError{message: message}} =
             MDExNative.to_html(@code_block_markdown, options)

    assert message =~ "is not enabled."
  end

  test "to_html returns a validation error for a Lumis header: that is an improper list" do
    header = [{:open_tag, "<div>"} | :improper]

    options = [
      syntax_highlight: [engine: :lumis, opts: [formatter: {:html_inline, header: header}]]
    ]

    assert {:error, %NimbleOptions.ValidationError{key: :syntax_highlight}} =
             MDExNative.to_html(@code_block_markdown, options)
  end

  test "to_html returns a validation error for syntax_highlight opts: that is not a keyword list" do
    options = [syntax_highlight: [engine: :lumis, opts: [:a]]]

    assert {:error, %NimbleOptions.ValidationError{key: :syntax_highlight}} =
             MDExNative.to_html(@code_block_markdown, options)
  end

  test "to_html returns an error tuple for a document when Lumis is not compiled" do
    options = [syntax_highlight: [engine: :lumis]]

    assert {:error, %MDEx.SyntaxHighlightError{}} =
             MDExNative.to_html(
               MDExNative.parse_document!(@code_block_markdown),
               options
             )
  end

  test "to_html returns an error tuple for a document when Syntect is not compiled" do
    options = [syntax_highlight: [engine: :syntect]]

    assert {:error, %MDEx.SyntaxHighlightError{}} =
             MDExNative.to_html(
               MDExNative.parse_document!(@code_block_markdown),
               options
             )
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

    @ammonia_html ~s|<script>x</script><h1>Title</h1><p><code>{:ok}</code></p>|

    test "sanitizes and escapes the content and the curly braces in code by default" do
      assert MDExNative.safe_html(@unsafe) ==
               "&lt;p&gt;a &amp;amp; b&lt;&#x2f;p&gt;&lt;code&gt;&lbrace;:ok&rbrace;&lt;&#x2f;code&gt;"
    end

    test "escape: [content: false] leaves the sanitized content unescaped" do
      assert MDExNative.safe_html(@unsafe, escape: [content: false]) ==
               "<p>a &amp; b</p><code>&lbrace;:ok&rbrace;</code>"
    end

    test "escape: [curly_braces_in_code: false] leaves the curly braces in code unescaped" do
      assert MDExNative.safe_html(@unsafe, escape: [content: false, curly_braces_in_code: false]) ==
               "<p>a &amp; b</p><code>{:ok}</code>"
    end

    test "sanitize: [rm_tags: tags] removes the tags it lists" do
      assert MDExNative.safe_html(@unsafe,
               sanitize: [rm_tags: ["p"]],
               escape: [content: false]
             ) ==
               "a &amp; b<code>&lbrace;:ok&rbrace;</code>"
    end

    for {escape_name, escape} <- [
          {"the default escape", []},
          {"escape: [content: false]", [content: false]},
          {"escape: [content: false, curly_braces_in_code: false]",
           [content: false, curly_braces_in_code: false]}
        ] do
      @escape escape

      test "sanitize: nil gives what sanitize: false gives with #{escape_name}" do
        assert MDExNative.safe_html(@unsafe, sanitize: nil, escape: @escape) ==
                 MDExNative.safe_html(@unsafe, sanitize: false, escape: @escape)
      end

      test "no sanitize: gives what sanitize: [] gives with #{escape_name}" do
        assert MDExNative.safe_html(@unsafe, escape: @escape) ==
                 MDExNative.safe_html(@unsafe, sanitize: [], escape: @escape)
      end
    end

    test "sanitize: nil turns the sanitizer off" do
      assert MDExNative.safe_html(@unsafe,
               sanitize: nil,
               escape: [content: false, curly_braces_in_code: false]
             ) == @unsafe
    end

    test "sanitize: false turns the sanitizer off" do
      assert MDExNative.safe_html(@unsafe,
               sanitize: false,
               escape: [content: false, curly_braces_in_code: false]
             ) == @unsafe
    end

    test "escape: nil gives the escape defaults with sanitize: nil" do
      assert {nil, MDExNative.safe_html(@unsafe, sanitize: nil, escape: nil)} ==
               {nil, MDExNative.safe_html(@unsafe, sanitize: nil, escape: [])}
    end

    test "escape: nil gives the escape defaults with sanitize: false" do
      assert {false, MDExNative.safe_html(@unsafe, sanitize: false, escape: nil)} ==
               {false, MDExNative.safe_html(@unsafe, sanitize: false, escape: [])}
    end

    for {sanitize_name, sanitize} <- [{"nil", nil}, {"false", false}],
        {escape_name, escape, same_as} <- [
          {"content: nil", [content: nil], [content: true]},
          {"curly_braces_in_code: nil", [curly_braces_in_code: nil],
           [curly_braces_in_code: true]},
          {"content: false, curly_braces_in_code: nil",
           [content: false, curly_braces_in_code: nil], [content: false]}
        ] do
      @sanitize sanitize
      @escape escape
      @same_as same_as

      test "nil inside escape: means true for escape: [#{escape_name}] with sanitize: #{sanitize_name}" do
        assert {@sanitize, @escape,
                MDExNative.safe_html(@unsafe, sanitize: @sanitize, escape: @escape)} ==
                 {@sanitize, @escape,
                  MDExNative.safe_html(@unsafe, sanitize: @sanitize, escape: @same_as)}
      end
    end

    test "raises what MDEx.safe_html/2 raises for the unknown top-level option :unknown" do
      error =
        assert_raise NimbleOptions.ValidationError, fn ->
          MDExNative.safe_html("<p>ok</p>", unknown: true)
        end

      assert {error.key, Exception.message(error)} == {:unknown, "unknown option :unknown"}
    end

    test "raises what MDEx.safe_html/2 raises for the unknown top-level option :escape_content" do
      error =
        assert_raise NimbleOptions.ValidationError, fn ->
          MDExNative.safe_html("<p>ok</p>", escape_content: false)
        end

      assert {error.key, Exception.message(error)} ==
               {:escape_content, "unknown option :escape_content"}
    end

    test "raises what MDEx.safe_html/2 raises for an unknown option inside escape:" do
      error =
        assert_raise NimbleOptions.ValidationError, fn ->
          MDExNative.safe_html("<p>ok</p>", sanitize: false, escape: [unknown: true])
        end

      assert {error.key, Exception.message(error)} == {:unknown, "unknown option :unknown"}
    end

    test "raises what MDEx.safe_html/2 raises for an escape: that is a list of atoms" do
      error =
        assert_raise NimbleOptions.ValidationError, fn ->
          MDExNative.safe_html("<p>ok</p>", escape: [:curly_braces_in_code])
        end

      assert {error.key, Exception.message(error)} ==
               {nil, "expected options to be a keyword list, got: [:curly_braces_in_code]"}
    end

    test "raises what MDEx.safe_html/2 raises for escape: false" do
      error =
        assert_raise NimbleOptions.ValidationError, fn ->
          MDExNative.safe_html("<p>ok</p>", escape: false)
        end

      assert {error.key, Exception.message(error)} ==
               {nil, "expected options to be a keyword list, got: false"}
    end

    test "raises what MDEx.safe_html/2 raises for escape: true" do
      error =
        assert_raise NimbleOptions.ValidationError, fn ->
          MDExNative.safe_html("<p>ok</p>", escape: true)
        end

      assert {error.key, Exception.message(error)} ==
               {nil, "expected options to be a keyword list, got: true"}
    end

    test "raises what MDEx.safe_html/2 raises for options that are not a keyword list" do
      error =
        assert_raise NimbleOptions.ValidationError, fn ->
          MDExNative.safe_html("<p>ok</p>", :x)
        end

      assert {error.key, Exception.message(error)} ==
               {nil, "expected options to be a keyword list, got: :x"}
    end

    test "MDExNative.Ammonia.safe_html/2 returns what escape: [content: false] returns" do
      assert MDExNative.Ammonia.safe_html(@ammonia_html) ==
               MDExNative.safe_html(@ammonia_html, escape: [content: false])
    end

    test "MDExNative.Ammonia.safe_html/2 takes escape_curly_braces_in_code: false as escape: [curly_braces_in_code: false]" do
      assert MDExNative.Ammonia.safe_html(@ammonia_html,
               sanitize: [rm_tags: ["h1"]],
               escape_curly_braces_in_code: false
             ) ==
               MDExNative.safe_html(@ammonia_html,
                 sanitize: [rm_tags: ["h1"]],
                 escape: [content: false, curly_braces_in_code: false]
               )
    end

    test "MDExNative.Ammonia.safe_html/2 takes escape_content: true as the default escape" do
      assert MDExNative.Ammonia.safe_html(@ammonia_html, escape_content: true) ==
               MDExNative.safe_html(@ammonia_html)
    end

    test "MDExNative.Ammonia.safe_html/2 raises ArgumentError for escape:" do
      assert_raise ArgumentError, fn ->
        MDExNative.Ammonia.safe_html(@ammonia_html, escape: [content: false])
      end
    end

    test "MDExNative.Ammonia.safe_html/2 raises FunctionClauseError for sanitize: false" do
      assert_raise FunctionClauseError, fn ->
        MDExNative.Ammonia.safe_html(@ammonia_html, sanitize: false)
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
    @lumis_wire %{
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

    test "reads the Lumis 0.10 wire format back into the options a caller writes" do
      assert %{engine: :lumis, opts: %{rainbow_brackets: true, formatter: {:html_inline, opts}}} =
               MDExNative.SyntaxHighlight.legacy(@lumis_wire)

      assert opts[:theme] == "dracula"
      assert opts[:pre_attrs] == [{"id", "x"}]
      assert opts[:highlight_lines] == %{lines: [1, 3..9//2], style: "color: red", class: nil}
      assert opts[:header] == %{open_tag: "<div>", close_tag: "</div>"}
    end

    test "reads a Lumis theme struct in the wire format back as the theme" do
      theme = %{__struct__: Lumis.Theme, name: "dracula"}

      assert %{opts: %{formatter: {:html_inline, opts}}} =
               MDExNative.SyntaxHighlight.legacy(
                 put_in(
                   @lumis_wire,
                   [:opts, :formatter],
                   {:html_inline, %{theme: {:theme, theme}}}
                 )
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

    test "reads multi-theme ids" do
      theme = %{__struct__: Lumis.Theme, name: "github_light"}

      assert %{opts: %{formatter: {:html_multi_themes, [themes: [light: ^theme]]}}} =
               MDExNative.SyntaxHighlight.legacy(%{
                 opts: %{formatter: {:html_multi_themes, %{themes: %{"light" => theme}}}}
               })
    end

    test "reads a terminal background" do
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
