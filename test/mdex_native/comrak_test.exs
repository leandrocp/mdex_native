defmodule MDExNative.ComrakTest do
  use ExUnit.Case

  alias MDExNative.Comrak.Attributes
  alias MDExNative.Comrak.BlockId
  alias MDExNative.Comrak.BlockQuote
  alias MDExNative.Comrak.Callout
  alias MDExNative.Comrak.CalloutTitle
  alias MDExNative.Comrak.Code
  alias MDExNative.Comrak.CodeBlock
  alias MDExNative.Comrak.CommentInline
  alias MDExNative.Comrak.Document
  alias MDExNative.Comrak.Escaped
  alias MDExNative.Comrak.EscapedTag
  alias MDExNative.Comrak.GridTable
  alias MDExNative.Comrak.GridTableCell
  alias MDExNative.Comrak.GridTableColumn
  alias MDExNative.Comrak.GridTableRow
  alias MDExNative.Comrak.Heading
  alias MDExNative.Comrak.Image
  alias MDExNative.Comrak.Link
  alias MDExNative.Comrak.LinkReferenceDefinition
  alias MDExNative.Comrak.ListItem
  alias MDExNative.Comrak.MathBlock
  alias MDExNative.Comrak.MultilineComment
  alias MDExNative.Comrak.Paragraph
  alias MDExNative.Comrak.Text
  alias MDExNative.Comrak.WikiLink

  @code_block_markdown """
  ```elixir
  IO.puts("Hello")
  ```
  """

  doctest MDExNative.Comrak

  test "anchorizes text" do
    assert MDExNative.Comrak.anchorize("Hello World") == "hello-world"
  end

  for url <- [
        "javascript:malicious",
        "Javascript:malicious",
        "data:malicious",
        "Data:malicious",
        "vbscript:malicious",
        "FILE:malicious"
      ] do
    @url url

    test "dangerous_url? flags #{url}" do
      assert MDExNative.Comrak.dangerous_url?(@url)
    end
  end

  for url <- [
        "data:image/png/x",
        "data:image/gif/x",
        "data:image/jpeg/x",
        "data:image/webp/x",
        "https://elixir-lang.org"
      ] do
    @url url

    test "dangerous_url? allows #{url}" do
      refute MDExNative.Comrak.dangerous_url?(@url)
    end
  end

  test "renders markdown with Comrak options" do
    html = MDExNative.Comrak.markdown_to_html!("- [x] done", extension: [tasklist: true])

    assert html =~ ~s(<input type="checkbox" checked="" disabled="" /> done)
  end

  describe "Obsidian comments" do
    @options [extension: [ofm_comments: true]]

    @comments_markdown "a %%inline <secret>%% b\n\n%%\nblock **secret**\n%%\n"
    @unclosed_comment_markdown "%%\nunfinished"

    test "parse_document keeps inline and block comments with their source positions" do
      document = MDExNative.Comrak.parse_document!(@comments_markdown, @options)

      assert %Document{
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

    test "markdown_to_html omits inline and block comments" do
      assert MDExNative.Comrak.markdown_to_html!(@comments_markdown, @options) == "<p>a  b</p>\n"
    end

    test "document_to_html omits inline and block comments of the AST" do
      document = MDExNative.Comrak.parse_document!(@comments_markdown, @options)

      assert MDExNative.Comrak.document_to_html!(document, @options) == "<p>a  b</p>\n"
    end

    test "document_to_commonmark writes inline and block comments of the AST back" do
      markdown = @comments_markdown
      document = MDExNative.Comrak.parse_document!(markdown, @options)

      assert MDExNative.Comrak.document_to_commonmark!(document, @options) == markdown
    end

    test "markdown_to_xml writes inline and block comments" do
      xml = MDExNative.Comrak.markdown_to_xml!(@comments_markdown, @options)
      assert xml =~ ~s(<comment xml:space="preserve">inline &lt;secret&gt;</comment>)
      assert xml =~ "block **secret**"
    end

    test "document_to_xml of the AST matches markdown_to_xml of the Markdown with comments" do
      document = MDExNative.Comrak.parse_document!(@comments_markdown, @options)
      xml = MDExNative.Comrak.markdown_to_xml!(@comments_markdown, @options)

      assert MDExNative.Comrak.document_to_xml!(document, @options) == xml
    end

    test "parse_document keeps an unclosed block comment open" do
      document = MDExNative.Comrak.parse_document!(@unclosed_comment_markdown, @options)

      assert %Document{nodes: [%MultilineComment{closed: false, literal: "\nunfinished"}]} =
               document
    end

    test "document_to_commonmark writes an unclosed block comment without adding a closing delimiter" do
      markdown = @unclosed_comment_markdown
      document = MDExNative.Comrak.parse_document!(markdown, @options)

      assert MDExNative.Comrak.document_to_commonmark!(document, @options) == markdown <> "\n"
    end

    test "document_to_html omits an unclosed block comment" do
      document = MDExNative.Comrak.parse_document!(@unclosed_comment_markdown, @options)

      assert MDExNative.Comrak.document_to_html!(document, @options) == ""
    end

    test "are off by default" do
      assert MDExNative.Comrak.markdown_to_html!("a %%hidden%% b") == "<p>a %%hidden%% b</p>\n"
    end

    test "are off with ofm_comments: false" do
      assert MDExNative.Comrak.markdown_to_html!("a %%hidden%% b",
               extension: [ofm_comments: false]
             ) ==
               "<p>a %%hidden%% b</p>\n"
    end

    test "leave comment syntax in code alone" do
      assert MDExNative.Comrak.markdown_to_html!("`%%inline%%`\n\n```\n%%block%%\n```", @options) ==
               "<p><code>%%inline%%</code></p>\n<pre><code>%%block%%\n</code></pre>\n"
    end
  end

  describe "Obsidian callouts" do
    @options [extension: [ofm_callouts: true]]

    for {marker, fold} <- [{"", :none}, {"+", :expanded}, {"-", :collapsed}] do
      @marker marker
      @fold fold
      @callout_markdown "> [!My Type|a&b]#{marker} **Title**\n> Body\n>\n> - item\n"
      @callout_html ~s(<div class="callout" data-callout="my-type" data-callout-metadata="a&amp;b" data-callout-fold="#{fold}">\n) <>
                      "<div class=\"callout-title\">\n<strong>Title</strong>\n</div>\n" <>
                      "<div class=\"callout-content\">\n<p>Body</p>\n<ul>\n<li>item</li>\n</ul>\n</div>\n</div>\n"

      test "parse_document keeps metadata, a Markdown title, nested body nodes and the #{fold} fold state" do
        fold = @fold
        document = MDExNative.Comrak.parse_document!(@callout_markdown, @options)

        assert %Document{
                 nodes: [
                   %Callout{
                     callout_type: "my-type",
                     metadata: "a&b",
                     fold: ^fold,
                     nodes: [
                       %CalloutTitle{
                         nodes: [
                           %Paragraph{
                             nodes: [%MDExNative.Comrak.Strong{nodes: [%Text{literal: "Title"}]}]
                           }
                         ]
                       },
                       %Paragraph{nodes: [%Text{literal: "Body"}]},
                       %MDExNative.Comrak.List{}
                     ],
                     sourcepos: %{start: {1, 1}, end: {4, 8}}
                   }
                 ]
               } = document
      end

      test "markdown_to_html renders the callout of the #{fold} fold state" do
        html = @callout_html

        assert MDExNative.Comrak.markdown_to_html!(@callout_markdown, @options) == html
      end

      test "document_to_html renders the callout of the #{fold} fold state from the AST" do
        html = @callout_html
        document = MDExNative.Comrak.parse_document!(@callout_markdown, @options)

        assert MDExNative.Comrak.document_to_html!(document, @options) == html
      end

      test "markdown_to_xml writes the callout of the #{fold} fold state" do
        fold = @fold
        xml = MDExNative.Comrak.markdown_to_xml!(@callout_markdown, @options)
        assert xml =~ ~s(<callout type="my-type" metadata="a&amp;b" fold="#{fold}">)
        assert xml =~ "<callout_title>"
      end

      test "document_to_xml of the AST matches markdown_to_xml of the Markdown for the #{fold} fold state" do
        document = MDExNative.Comrak.parse_document!(@callout_markdown, @options)
        xml = MDExNative.Comrak.markdown_to_xml!(@callout_markdown, @options)

        assert MDExNative.Comrak.document_to_xml!(document, @options) == xml
      end

      test "document_to_commonmark writes the callout header of the #{fold} fold state" do
        marker = @marker
        document = MDExNative.Comrak.parse_document!(@callout_markdown, @options)

        commonmark = MDExNative.Comrak.document_to_commonmark!(document, @options)
        assert commonmark =~ "> [!my-type|a&b]#{marker} **Title**"
      end

      test "markdown_to_html renders document_to_commonmark output of the #{fold} fold state as the original" do
        html = @callout_html
        document = MDExNative.Comrak.parse_document!(@callout_markdown, @options)
        commonmark = MDExNative.Comrak.document_to_commonmark!(document, @options)

        assert MDExNative.Comrak.markdown_to_html!(commonmark, @options) == html
      end
    end

    test "parse as block quotes by default" do
      markdown = "> [!note]\n> Body"

      assert %Document{nodes: [%MDExNative.Comrak.BlockQuote{}]} =
               MDExNative.Comrak.parse_document!(markdown)
    end

    test "parse_document reads a callout without metadata, fold or title with ofm_callouts" do
      markdown = "> [!note]\n> Body"

      assert %Document{nodes: [%Callout{metadata: nil, fold: :none, nodes: [%Paragraph{}]}]} =
               MDExNative.Comrak.parse_document!(markdown, @options)
    end

    test "markdown_to_html gives a callout without a title the name of its type" do
      markdown = "> [!note]\n> Body"

      html = MDExNative.Comrak.markdown_to_html!(markdown, @options)
      assert html =~ ~s(<div class="callout-title">Note</div>)
    end

    test "take precedence over alerts for an untitled callout" do
      markdown = "> [!note]\n> Body"
      html = MDExNative.Comrak.markdown_to_html!(markdown, @options)

      both = [extension: [ofm_callouts: true, alerts: true]]
      assert MDExNative.Comrak.markdown_to_html!(markdown, both) == html
    end

    test "leave a titled note to alerts when alerts are also enabled" do
      both = [extension: [ofm_callouts: true, alerts: true]]

      assert %Document{nodes: [%MDExNative.Comrak.Alert{title: "Title"}]} =
               MDExNative.Comrak.parse_document!("> [!note]Title\n> Body", both)
    end
  end

  describe "Obsidian block IDs" do
    @options [extension: [ofm_block_ids: true]]

    @block_ids_markdown "Some paragraph ^abc-1\n\n- item ^Up\n"
    @block_ids_html ~s(<p id="^abc-1">Some paragraph </p>\n<ul>\n<li id="^Up">item </li>\n</ul>\n)

    test "parse_document places a block ID at the end of the block it labels" do
      document = MDExNative.Comrak.parse_document!(@block_ids_markdown, @options)

      assert %Document{
               nodes: [
                 %Paragraph{
                   nodes: [
                     %Text{literal: "Some paragraph "},
                     %BlockId{name: "abc-1", sourcepos: %{start: {1, 16}, end: {1, 21}}}
                   ]
                 },
                 %MDExNative.Comrak.List{
                   nodes: [
                     %MDExNative.Comrak.ListItem{
                       nodes: [%Paragraph{nodes: [_, %BlockId{name: "Up"}]}]
                     }
                   ]
                 }
               ]
             } = document
    end

    test "markdown_to_html renders a block ID as the id of the block it labels" do
      html = @block_ids_html
      assert MDExNative.Comrak.markdown_to_html!(@block_ids_markdown, @options) == html
    end

    test "document_to_html renders a block ID of the AST as the id of the block it labels" do
      html = @block_ids_html
      document = MDExNative.Comrak.parse_document!(@block_ids_markdown, @options)

      assert MDExNative.Comrak.document_to_html!(document, @options) == html
    end

    test "document_to_commonmark writes the block IDs of the AST back" do
      markdown = @block_ids_markdown
      document = MDExNative.Comrak.parse_document!(markdown, @options)

      assert MDExNative.Comrak.document_to_commonmark!(document, @options) == markdown
    end

    test "document_to_xml writes a block ID as a block_id element" do
      document = MDExNative.Comrak.parse_document!(@block_ids_markdown, @options)

      assert MDExNative.Comrak.document_to_xml!(document, @options) =~
               ~s(<block_id name="abc-1" />)
    end

    test "are opt-in" do
      markdown = "Some paragraph ^abc-1\n\n- item ^Up\n"

      assert MDExNative.Comrak.markdown_to_html!(markdown) ==
               "<p>Some paragraph ^abc-1</p>\n<ul>\n<li>item ^Up</li>\n</ul>\n"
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
      assert %Document{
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
             } = MDExNative.Comrak.parse_document!(@grid_table, @options)
    end

    test "markdown_to_html renders head, spanned body and foot cells without column widths" do
      html = MDExNative.Comrak.markdown_to_html!(@grid_table, @options)

      assert html =~
               ~s(<thead>\n<tr>\n<th align="left">a</th>\n<th align="right">b</th>\n</tr>\n</thead>)

      assert html =~ ~s(<td rowspan="2" align="right">d\nd\nd</td>)
      assert html =~ ~s(<tfoot>\n<tr>\n<td colspan="2" align="left">f</td>\n</tr>\n</tfoot>)
      refute html =~ "<colgroup>"
    end

    test "document_to_html of the AST matches markdown_to_html of the Markdown" do
      document = MDExNative.Comrak.parse_document!(@grid_table, @options)
      html = MDExNative.Comrak.markdown_to_html!(@grid_table, @options)

      assert MDExNative.Comrak.document_to_html!(document, @options) == html
    end

    test "markdown_to_html renders document_to_commonmark output as the original" do
      document = MDExNative.Comrak.parse_document!(@grid_table, @options)
      html = MDExNative.Comrak.markdown_to_html!(@grid_table, @options)

      commonmark = MDExNative.Comrak.document_to_commonmark!(document, @options)
      assert MDExNative.Comrak.markdown_to_html!(commonmark, @options) == html
    end

    test "write percent column widths with grid_table_widths" do
      assert MDExNative.Comrak.markdown_to_html!(@grid_table,
               extension: [grid_table: true],
               render: [grid_table_widths: true]
             ) =~
               ~s(<colgroup>\n<col style="width:33.33%" />\n<col style="width:66.67%" />\n</colgroup>)
    end

    test "write column widths between borders in the source with grid_table_width_unit: :ch" do
      assert MDExNative.Comrak.markdown_to_html!(@grid_table,
               extension: [grid_table: true],
               render: [grid_table_widths: true, grid_table_width_unit: :ch]
             ) =~
               ~s(<colgroup>\n<col style="width:3ch" />\n<col style="width:6ch" />\n</colgroup>)
    end

    test "default grid_table_width_unit to :percent" do
      assert MDExNative.Comrak.markdown_to_html!(@grid_table,
               extension: [grid_table: true],
               render: [grid_table_widths: true, grid_table_width_unit: :percent]
             ) ==
               MDExNative.Comrak.markdown_to_html!(@grid_table,
                 extension: [grid_table: true],
                 render: [grid_table_widths: true]
               )
    end

    test "write no column widths with only grid_table_width_unit" do
      refute MDExNative.Comrak.markdown_to_html!(@grid_table,
               extension: [grid_table: true],
               render: [grid_table_width_unit: :ch]
             ) =~ "<colgroup>"
    end

    test "is opt-in" do
      assert MDExNative.Comrak.markdown_to_html!(@grid_table) =~ "<p>+---+------+\n"
    end
  end

  describe "link reference definitions" do
    @markdown "[Foo  Bar]: https://x.com \"T\"\n\n[foo bar]\n"

    test "are consumed by default" do
      assert %Document{nodes: [%Paragraph{}]} = MDExNative.Comrak.parse_document!(@markdown)
    end

    @leave_options [parse: [leave_link_reference_definitions: true]]

    test "parse_document keeps them in the AST with leave_link_reference_definitions" do
      options = @leave_options
      document = MDExNative.Comrak.parse_document!(@markdown, options)

      assert %Document{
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

    test "document_to_html resolves links through them when kept in the AST" do
      options = @leave_options
      document = MDExNative.Comrak.parse_document!(@markdown, options)

      assert MDExNative.Comrak.document_to_html!(document, options) ==
               ~s(<p><a href="https://x.com" title="T">foo bar</a></p>\n)
    end

    test "document_to_commonmark writes them back when kept in the AST" do
      options = @leave_options
      document = MDExNative.Comrak.parse_document!(@markdown, options)

      assert MDExNative.Comrak.document_to_commonmark!(document, options) ==
               ~s{[Foo Bar]: https://x.com "T"\n\n[foo bar](https://x.com "T")\n}
    end

    @nested_definitions_markdown "> [a\\]b]: /u 'q\"t'\n\n- [c]: /v\n"

    test "parse_document keeps them in block quotes and list items with the label as written" do
      markdown = @nested_definitions_markdown
      options = @leave_options

      assert %Document{
               nodes: [
                 %BlockQuote{
                   nodes: [%LinkReferenceDefinition{label: "a\\]b", url: "/u", title: "q\"t"}]
                 },
                 %MDExNative.Comrak.List{
                   nodes: [%ListItem{nodes: [%LinkReferenceDefinition{label: "c"}]}]
                 }
               ]
             } = MDExNative.Comrak.parse_document!(markdown, options)
    end

    test "document_to_commonmark writes them back from block quotes and list items" do
      options = @leave_options
      document = MDExNative.Comrak.parse_document!(@nested_definitions_markdown, options)

      assert MDExNative.Comrak.document_to_commonmark!(document, options) ==
               ~s(> [a\\]b]: /u "q\\"t"\n\n- [c]: /v\n)
    end

    @built_definition_document %Document{
      nodes: [
        %LinkReferenceDefinition{label: "  Foo\n  Bar ", url: "/new", title: "T"},
        %Paragraph{
          nodes: [%Link{url: "/old", title: "", nodes: [%Text{literal: "foo bar"}]}]
        }
      ]
    }

    test "document_to_html leaves resolved links alone when built in Elixir" do
      assert MDExNative.Comrak.document_to_html!(@built_definition_document) ==
               ~s(<p><a href="/old">foo bar</a></p>\n)
    end

    test "document_to_commonmark writes a normalized label when built in Elixir" do
      assert MDExNative.Comrak.document_to_commonmark!(@built_definition_document) ==
               ~s{[Foo Bar]: /new "T"\n\n[foo bar](/old)\n}
    end

    test "document_to_xml writes a normalized label when built in Elixir" do
      assert MDExNative.Comrak.document_to_xml!(@built_definition_document) =~
               ~s(<link_reference_definition label="Foo Bar" destination="/new" title="T" />)
    end
  end

  describe "math blocks" do
    @options [extension: [math_dollars: true, math_dollars_block: true]]

    @math_markdown "$$\nx = *1*\n\ny\n$$\n"
    @math_html ~s(<div data-math-style="display">\nx = *1*\n\ny\n</div>\n)

    test "parse_document reads lines between $$ fences as display math" do
      document = MDExNative.Comrak.parse_document!(@math_markdown, @options)

      assert %Document{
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

    test "markdown_to_html renders lines between $$ fences as display math" do
      html = @math_html
      assert MDExNative.Comrak.markdown_to_html!(@math_markdown, @options) == html
    end

    test "document_to_html renders a math block of the AST as display math" do
      html = @math_html
      document = MDExNative.Comrak.parse_document!(@math_markdown, @options)

      assert MDExNative.Comrak.document_to_html!(document, @options) == html
    end

    test "document_to_commonmark writes a math block of the AST back between $$ fences" do
      markdown = @math_markdown
      document = MDExNative.Comrak.parse_document!(markdown, @options)

      assert MDExNative.Comrak.document_to_commonmark!(document, @options) == markdown
    end

    test "run to the end of the document when unclosed" do
      assert %Document{nodes: [%MathBlock{literal: "x\n", closed: false}]} =
               MDExNative.Comrak.parse_document!("$$\nx\n", @options)
    end

    test "need math_dollars too" do
      assert %Document{nodes: [%Paragraph{}]} =
               MDExNative.Comrak.parse_document!("$$\nx\n$$\n",
                 extension: [math_dollars_block: true]
               )
    end
  end

  describe "invalid input" do
    test "parse_document returns an error for Markdown that isn't valid UTF-8" do
      assert {:error, %MDExNative.InvalidInputError{reason: :invalid_utf8}} =
               MDExNative.Comrak.parse_document(<<255, ?a>>, [])
    end

    test "markdown_to_html returns an error for Markdown that isn't valid UTF-8" do
      assert {:error, %MDExNative.InvalidInputError{reason: :invalid_utf8}} =
               MDExNative.Comrak.markdown_to_html(<<255, ?a>>, [])
    end

    test "markdown_to_xml returns an error for Markdown that isn't valid UTF-8" do
      assert {:error, %MDExNative.InvalidInputError{reason: :invalid_utf8}} =
               MDExNative.Comrak.markdown_to_xml(<<255, ?a>>, [])
    end

    test "document_to_html returns an error for a document it cannot decode" do
      document = %Document{nodes: [%Heading{nodes: [%Text{literal: "x"}], level: -1}]}

      assert {:error, %MDExNative.InvalidInputError{reason: :invalid_document}} =
               MDExNative.Comrak.document_to_html(document, [])
    end

    test "document_to_xml returns an error for a document it cannot decode" do
      document = %Document{nodes: [%Heading{nodes: [%Text{literal: "x"}], level: -1}]}

      assert {:error, %MDExNative.InvalidInputError{reason: :invalid_document}} =
               MDExNative.Comrak.document_to_xml(document, [])
    end

    test "document_to_commonmark returns an error for a document it cannot decode" do
      document = %Document{nodes: [%Heading{nodes: [%Text{literal: "x"}], level: -1}]}

      assert {:error, %MDExNative.InvalidInputError{reason: :invalid_document}} =
               MDExNative.Comrak.document_to_commonmark(document, [])
    end
  end

  describe "heading levels" do
    for level <- 1..6 do
      @level level

      test "renders level #{level}" do
        level = @level
        document = %Document{nodes: [%Heading{nodes: [%Text{literal: "x"}], level: level}]}
        assert MDExNative.Comrak.document_to_html!(document) == "<h#{level}>x</h#{level}>\n"
      end
    end

    for level <- [0, 7, 300, -1] do
      @level level

      test "rejects level #{level} instead of truncating it" do
        document = %Document{nodes: [%Heading{nodes: [%Text{literal: "x"}], level: @level}]}

        assert {:error, %MDExNative.InvalidInputError{reason: :invalid_document}} =
                 MDExNative.Comrak.document_to_html(document)
      end
    end
  end

  describe "parse time limit" do
    # Takes well over a millisecond to parse even in a release build, and every
    # Comrak cancellation checkpoint after the deadline stops it.
    @slow_markdown String.duplicate("a *b* [c](d) ", 50_000)

    test "parse_document past its time limit returns an error without partial output" do
      assert {:error, %MDExNative.ParseTimeExceededError{parse_time: 1} = error} =
               MDExNative.Comrak.parse_document(@slow_markdown, budget: [parse_time: 1])

      assert Exception.message(error) == "Markdown parsing exceeded its 1 ms time limit"
    end

    test "parse_document! past its time limit raises without partial output" do
      assert_raise MDExNative.ParseTimeExceededError, fn ->
        MDExNative.Comrak.parse_document!(@slow_markdown, budget: [parse_time: 1])
      end
    end

    test "markdown_to_html past its time limit returns an error without partial output" do
      assert {:error, %MDExNative.ParseTimeExceededError{parse_time: 1} = error} =
               MDExNative.Comrak.markdown_to_html(@slow_markdown, budget: [parse_time: 1])

      assert Exception.message(error) == "Markdown parsing exceeded its 1 ms time limit"
    end

    test "markdown_to_html! past its time limit raises without partial output" do
      assert_raise MDExNative.ParseTimeExceededError, fn ->
        MDExNative.Comrak.markdown_to_html!(@slow_markdown, budget: [parse_time: 1])
      end
    end

    test "markdown_to_xml past its time limit returns an error without partial output" do
      assert {:error, %MDExNative.ParseTimeExceededError{parse_time: 1} = error} =
               MDExNative.Comrak.markdown_to_xml(@slow_markdown, budget: [parse_time: 1])

      assert Exception.message(error) == "Markdown parsing exceeded its 1 ms time limit"
    end

    test "markdown_to_xml! past its time limit raises without partial output" do
      assert_raise MDExNative.ParseTimeExceededError, fn ->
        MDExNative.Comrak.markdown_to_xml!(@slow_markdown, budget: [parse_time: 1])
      end
    end

    for {name, budget} <- [
          {"a zero parse_time", [parse_time: 0]},
          {"a generous parse_time", [parse_time: 60_000]},
          {"a nil parse_time", [parse_time: nil]},
          {"a nil budget", nil}
        ] do
      @budget budget

      test "#{name} leaves the output unchanged" do
        {:ok, html} = MDExNative.Comrak.markdown_to_html(@slow_markdown)

        assert MDExNative.Comrak.markdown_to_html(@slow_markdown, budget: @budget) == {:ok, html}
      end
    end

    for {name, parse_time} <- [{"negative", -1}, {"float", 1.5}, {"string", "1000"}] do
      @parse_time parse_time

      test "rejects a #{name} parse time" do
        assert {:error, %NimbleOptions.ValidationError{keys_path: [:budget], key: :parse_time}} =
                 MDExNative.Comrak.markdown_to_html("# Hi", budget: [parse_time: @parse_time])
      end
    end

    for {name, budget} <- [{"an integer", 1_000}, {"a string", "1000"}, {"an atom", :fast}] do
      @budget budget

      test "rejects #{name} budget" do
        assert {:error, %NimbleOptions.ValidationError{key: :budget}} =
                 MDExNative.Comrak.markdown_to_html("# Hi", budget: @budget)
      end
    end
  end

  describe "parse memory limit" do
    # Parsing this holds far more than 1 KB and far less than 1 GB.
    @large_markdown String.duplicate("a *b* [c](d) ", 50_000)

    test "parse_document past its memory limit returns an error without partial output" do
      assert {:error, %MDExNative.ParseMemoryExceededError{parse_memory: 1_000} = error} =
               MDExNative.Comrak.parse_document(@large_markdown, budget: [parse_memory: 1_000])

      assert Exception.message(error) ==
               "Markdown parsing exceeded its 1000 byte memory limit"
    end

    test "parse_document! past its memory limit raises without partial output" do
      assert_raise MDExNative.ParseMemoryExceededError, fn ->
        MDExNative.Comrak.parse_document!(@large_markdown, budget: [parse_memory: 1_000])
      end
    end

    test "markdown_to_html past its memory limit returns an error without partial output" do
      assert {:error, %MDExNative.ParseMemoryExceededError{parse_memory: 1_000} = error} =
               MDExNative.Comrak.markdown_to_html(@large_markdown, budget: [parse_memory: 1_000])

      assert Exception.message(error) ==
               "Markdown parsing exceeded its 1000 byte memory limit"
    end

    test "markdown_to_html! past its memory limit raises without partial output" do
      assert_raise MDExNative.ParseMemoryExceededError, fn ->
        MDExNative.Comrak.markdown_to_html!(@large_markdown, budget: [parse_memory: 1_000])
      end
    end

    test "markdown_to_xml past its memory limit returns an error without partial output" do
      assert {:error, %MDExNative.ParseMemoryExceededError{parse_memory: 1_000} = error} =
               MDExNative.Comrak.markdown_to_xml(@large_markdown, budget: [parse_memory: 1_000])

      assert Exception.message(error) ==
               "Markdown parsing exceeded its 1000 byte memory limit"
    end

    test "markdown_to_xml! past its memory limit raises without partial output" do
      assert_raise MDExNative.ParseMemoryExceededError, fn ->
        MDExNative.Comrak.markdown_to_xml!(@large_markdown, budget: [parse_memory: 1_000])
      end
    end

    for {name, budget} <- [
          {"a zero", [parse_memory: 0]},
          {"a generous", [parse_memory: 1_000_000_000]},
          {"a nil", [parse_memory: nil]}
        ] do
      @budget budget

      test "#{name} memory limit leaves the output unchanged" do
        {:ok, html} = MDExNative.Comrak.markdown_to_html(@large_markdown)

        assert MDExNative.Comrak.markdown_to_html(@large_markdown, budget: @budget) ==
                 {:ok, html}
      end
    end

    test "reports the memory limit when the parse exceeds it within the time limit" do
      assert {:error, %MDExNative.ParseMemoryExceededError{parse_memory: 1_000}} =
               MDExNative.Comrak.markdown_to_html(@large_markdown,
                 budget: [parse_time: 60_000, parse_memory: 1_000]
               )
    end

    test "reports the time limit when the parse exceeds it within the memory limit" do
      assert {:error, %MDExNative.ParseTimeExceededError{parse_time: 1}} =
               MDExNative.Comrak.markdown_to_html(@large_markdown,
                 budget: [parse_time: 1, parse_memory: 1_000_000_000]
               )
    end

    test "counts memory the parse frees before it finishes" do
      markdown = "[a]: /" <> String.duplicate("x", 100_000)

      assert {:error, %MDExNative.ParseMemoryExceededError{parse_memory: 65_536}} =
               MDExNative.Comrak.parse_document(markdown, budget: [parse_memory: 65_536])
    end

    for {name, parse_memory} <- [{"negative", -1}, {"float", 1.5}, {"string", "1000"}] do
      @parse_memory parse_memory

      test "rejects a #{name} memory limit" do
        assert {:error, %NimbleOptions.ValidationError{keys_path: [:budget], key: :parse_memory}} =
                 MDExNative.Comrak.markdown_to_html("# Hi", budget: [parse_memory: @parse_memory])
      end
    end
  end

  describe "wikilink embeds" do
    for {option, target} <- [
          wikilinks_title_after_pipe: "page|Label",
          wikilinks_title_before_pipe: "Label|page"
        ] do
      @option option
      @target target
      @wikilink_options [extension: [{option, true}]]
      @wikilink_markdown "![[#{target}]] [[#{target}]]"

      test "parse_document keeps the embed flag of wikilinks with #{option}" do
        document = MDExNative.Comrak.parse_document!(@wikilink_markdown, @wikilink_options)

        assert %Document{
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

      test "markdown_to_html renders embeds and links alike with #{option}" do
        html =
          ~s(<p><a href="page" data-wikilink="true">Label</a> <a href="page" data-wikilink="true">Label</a></p>\n)

        assert MDExNative.Comrak.markdown_to_html!(@wikilink_markdown, @wikilink_options) == html
      end

      test "document_to_html renders embeds and links of the AST alike with #{option}" do
        options = @wikilink_options
        document = MDExNative.Comrak.parse_document!(@wikilink_markdown, options)

        html =
          ~s(<p><a href="page" data-wikilink="true">Label</a> <a href="page" data-wikilink="true">Label</a></p>\n)

        assert MDExNative.Comrak.document_to_html!(document, options) == html
      end

      test "document_to_commonmark writes embeds and links of the AST back with #{option}" do
        options = @wikilink_options
        markdown = @wikilink_markdown
        document = MDExNative.Comrak.parse_document!(markdown, options)

        assert MDExNative.Comrak.document_to_commonmark!(document, options) == markdown <> "\n"
      end

      test "markdown_to_xml writes the embed flag of wikilinks with #{option}" do
        xml = MDExNative.Comrak.markdown_to_xml!(@wikilink_markdown, @wikilink_options)
        assert xml =~ ~s(<wikilink destination="page" embed="true">)
        assert xml =~ ~s(<wikilink destination="page" embed="false">)
      end

      test "document_to_xml of the AST matches markdown_to_xml of the Markdown with #{option}" do
        options = @wikilink_options
        document = MDExNative.Comrak.parse_document!(@wikilink_markdown, options)
        xml = MDExNative.Comrak.markdown_to_xml!(@wikilink_markdown, options)

        assert MDExNative.Comrak.document_to_xml!(document, options) == xml
      end

      test "renders embeds as text with wikilinks_ignore_embeds and #{option}" do
        option = @option
        target = @target
        markdown = "![[#{target}]] [[#{target}]]"
        ignore = [extension: [{option, true}, {:wikilinks_ignore_embeds, true}]]

        assert MDExNative.Comrak.markdown_to_html!(markdown, ignore) ==
                 ~s(<p>![[#{target}]] <a href="page" data-wikilink="true">Label</a></p>\n)
      end
    end
  end

  @wide_table_columns 1024
  @wide_table_row Enum.map_join(1..@wide_table_columns, "|", &"v#{&1}")
  @wide_table_markdown Enum.map_join(1..@wide_table_columns, "|", &"h#{&1}") <>
                         "\n" <>
                         Enum.map_join(1..@wide_table_columns, "|", fn i ->
                           if rem(i, 2) == 1, do: ":--", else: "--:"
                         end) <>
                         "\n#{@wide_table_row}\n#{@wide_table_row}\n\ncenter\n:--:\nlast\n"
  @wide_table_headers Enum.map_join(1..@wide_table_columns, fn i ->
                        alignment = if rem(i, 2) == 1, do: "left", else: "right"
                        ~s(<th align="#{alignment}">h#{i}</th>\n)
                      end)
  @wide_table_cells Enum.map_join(1..@wide_table_columns, fn i ->
                      alignment = if rem(i, 2) == 1, do: "left", else: "right"
                      ~s(<td align="#{alignment}">v#{i}</td>\n)
                    end)
  @wide_table_html "<table>\n<thead>\n<tr>\n#{@wide_table_headers}</tr>\n</thead>\n<tbody>\n" <>
                     "<tr>\n#{@wide_table_cells}</tr>\n<tr>\n#{@wide_table_cells}</tr>\n</tbody>\n</table>\n" <>
                     "<table>\n<thead>\n<tr>\n<th align=\"center\">center</th>\n</tr>\n</thead>\n" <>
                     "<tbody>\n<tr>\n<td align=\"center\">last</td>\n</tr>\n</tbody>\n</table>\n"

  test "markdown_to_html renders wide tables with correct alignment across rows and separate tables" do
    options = [extension: [table: true]]
    expected = @wide_table_html

    assert MDExNative.Comrak.markdown_to_html!(@wide_table_markdown, options) == expected
  end

  test "document_to_html renders wide tables of the AST with correct alignment across rows and separate tables" do
    options = [extension: [table: true]]
    expected = @wide_table_html
    document = MDExNative.Comrak.parse_document!(@wide_table_markdown, options)
    assert MDExNative.Comrak.document_to_html!(document, options) == expected
  end

  test "renders heading anchors using Comrak 0.54 markup" do
    assert MDExNative.Comrak.markdown_to_html!("# Hello",
             extension: [header_id_prefix: "user-content-"]
           ) ==
             ~s(<h1 id="user-content-hello">Hello) <>
               ~s(<a href="#hello" aria-label="Link to heading 'Hello'" ) <>
               ~s(data-heading-content="Hello" class="anchor"></a></h1>\n)
  end

  test "renders LaTeX-delimited math when math_latex is enabled" do
    markdown = ~S"Inline \(1 + 2\) and display \[x = y\]"

    assert MDExNative.Comrak.markdown_to_html!(markdown, extension: [math_latex: true]) ==
             "<p>Inline <span data-math-style=\"inline\">1 + 2</span> and display " <>
               "<span data-math-style=\"display\">x = y</span></p>\n"
  end

  test "renders LaTeX-delimited math as text by default" do
    markdown = ~S"Inline \(1 + 2\) and display \[x = y\]"

    assert MDExNative.Comrak.markdown_to_html!(markdown) ==
             "<p>Inline (1 + 2) and display [x = y]</p>\n"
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
      MDExNative.Comrak.parse_document!(markdown,
        extension: [
          header_attributes: true,
          fenced_code_attributes: true,
          inline_code_attributes: true,
          link_attributes: true
        ]
      )

    assert %Document{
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

    assert MDExNative.Comrak.markdown_to_html!(markdown,
             extension: extension,
             render: [unsafe: true]
           ) ==
             ~s(<p><a href="https://example.com" id="docs" class="external" rel="nofollow">link</a> ) <>
               ~s(<code>code</code> ) <>
               ~s(<img src="i.png" alt="i" width="1" /></p>\n)
  end

  test "omits node attributes on links and images when safe" do
    markdown =
      "[link](https://example.com){#docs .external rel=nofollow} `code`{.lang} ![i](i.png){width=1}"

    extension = [inline_code_attributes: true, link_attributes: true]

    assert MDExNative.Comrak.markdown_to_html!(markdown, extension: extension) ==
             ~s(<p><a href="https://example.com">link</a> <code>code</code> <img src="i.png" alt="i" /></p>\n)
  end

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
                     ~s(<p><a href="/u" title="T" class="x">a</a> <code class="y">c</code> <img src="i.png" alt="i" width="1" /></p>\n)

  test "markdown_to_html renders node attributes on every supported node with render.attributes" do
    html = @attributes_html

    assert MDExNative.Comrak.markdown_to_html!(@attributes_markdown,
             extension: @attributes_extension,
             render: [unsafe: true, attributes: true]
           ) == html
  end

  test "document_to_html renders node attributes on every supported node of the AST with render.attributes" do
    html = @attributes_html

    document =
      MDExNative.Comrak.parse_document!(@attributes_markdown, extension: @attributes_extension)

    assert MDExNative.Comrak.document_to_html!(document, render: [unsafe: true, attributes: true]) ==
             html
  end

  test "renders node attributes only on links and images when unsafe without render.attributes" do
    assert MDExNative.Comrak.markdown_to_html!(@attributes_markdown,
             extension: @attributes_extension,
             render: [unsafe: true]
           ) ==
             ~s|<h1>Title</h1>\n<pre><code class="language-rust">fn main() {}\n</code></pre>\n| <>
               ~s(<p><a href="/u" title="T" class="x">a</a> <code>c</code> <img src="i.png" alt="i" width="1" /></p>\n)
  end

  test "renders no node attributes with render.attributes when safe" do
    assert MDExNative.Comrak.markdown_to_html!(@attributes_markdown,
             extension: @attributes_extension,
             render: [attributes: true]
           ) ==
             ~s|<h1>Title</h1>\n<pre><code class="language-rust">fn main() {}\n</code></pre>\n| <>
               ~s(<p><a href="/u" title="T">a</a> <code>c</code> <img src="i.png" alt="i" /></p>\n)
  end

  test "writes node attributes of every supported node back to CommonMark" do
    extension = @attributes_extension
    document = MDExNative.Comrak.parse_document!(@attributes_markdown, extension: extension)

    assert MDExNative.Comrak.document_to_commonmark!(document, extension: extension) ==
             ~s|# Title {#t .c}\n\n```rust {#main .n}\nfn main() {}\n```\n\n| <>
               ~s|[a](/u "T"){.x href="/v" title=O} `c`{.y} ![i](i.png){width=1}\n|
  end

  @attributed_link_document %Document{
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

  for {name, render} <- [
        {"when unsafe", [unsafe: true]},
        {"when unsafe with render.attributes", [unsafe: true, attributes: true]}
      ] do
    @render render

    test "renders node attributes set on a document #{name}, skipping unsafe keys" do
      assert MDExNative.Comrak.document_to_html!(@attributed_link_document, render: @render) ==
               ~s(<p><a href="https://example.com" target="_blank">link</a></p>\n)
    end
  end

  test "omits node attributes set on a document when safe" do
    assert MDExNative.Comrak.document_to_html!(@attributed_link_document) ==
             ~s(<p><a href="https://example.com">link</a></p>\n)
  end

  test "writes node attributes set on a document to CommonMark, skipping unsafe keys" do
    assert MDExNative.Comrak.document_to_commonmark!(@attributed_link_document,
             extension: [link_attributes: true]
           ) ==
             "[link](https://example.com){target=_blank}\n"
  end

  test "renders alerts with semantic HTML" do
    markdown = "> [!note]\n> Something of note"

    assert MDExNative.Comrak.markdown_to_html!(markdown,
             extension: [alerts: true],
             render: [alert_style: :semantic]
           ) ==
             "<aside class=\"admonition note\">\n" <>
               "<p class=\"admonition-title\">Note</p>\n" <>
               "<p>Something of note</p>\n" <>
               "</aside>\n"
  end

  test "renders markdown with sanitize keyword options" do
    assert MDExNative.Comrak.markdown_to_html!("<h1>Title</h1><p>Content</p>",
             render: [unsafe: true],
             sanitize: [rm_tags: ["h1"]]
           ) == "Title<p>Content</p>\n"
  end

  test "markdown_to_html! returns the rendered string" do
    assert MDExNative.Comrak.markdown_to_html!("**bold**") == "<p><strong>bold</strong></p>\n"
  end

  test "markdown_to_xml! returns the rendered string" do
    assert MDExNative.Comrak.markdown_to_xml!("# Hello") =~ ~s(<heading level="1">)
  end

  test "preserves curly braces in code by default" do
    markdown = """
    Inline `%{}`.

    ```elixir
    %{}
    ```
    """

    assert MDExNative.Comrak.markdown_to_html!(markdown) ==
             "<p>Inline <code>%{}</code>.</p>\n" <>
               "<pre><code class=\"language-elixir\">%{}\n</code></pre>\n"
  end

  test "escapes curly braces in code when phoenix_heex is enabled" do
    markdown = """
    Inline `%{}`.

    ```elixir
    %{}
    ```
    """

    assert MDExNative.Comrak.markdown_to_html!(markdown, extension: [phoenix_heex: true]) ==
             "<p>Inline <code>%&lbrace;&rbrace;</code>.</p>\n" <>
               "<pre><code class=\"language-elixir\">%&lbrace;&rbrace;\n</code></pre>\n"
  end

  test "document_to_html renders a parsed document" do
    document = MDExNative.Comrak.parse_document!("# Hello")

    assert MDExNative.Comrak.document_to_html!(document) == "<h1>Hello</h1>\n"
  end

  test "document_to_xml renders a parsed document" do
    document = MDExNative.Comrak.parse_document!("# Hello")

    assert MDExNative.Comrak.document_to_xml!(document) =~ ~s(<heading level="1">)
  end

  test "document_to_commonmark renders a parsed document" do
    document = MDExNative.Comrak.parse_document!("# Hello")

    assert MDExNative.Comrak.document_to_commonmark!(document) == "# Hello\n"
  end

  @curly_code_document %Document{
    nodes: [
      %MDExNative.Comrak.CodeBlock{
        info: "elixir",
        literal: "%{}\n"
      }
    ]
  }

  test "document_to_html preserves curly braces in code by default" do
    assert MDExNative.Comrak.document_to_html!(@curly_code_document) ==
             "<pre><code class=\"language-elixir\">%{}\n</code></pre>\n"
  end

  test "document_to_html escapes curly braces in code when phoenix_heex is enabled" do
    assert MDExNative.Comrak.document_to_html!(@curly_code_document,
             extension: [phoenix_heex: true]
           ) ==
             "<pre><code class=\"language-elixir\">%&lbrace;&rbrace;\n</code></pre>\n"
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

  test "parse_document reads a mixed markdown document into the document AST" do
    document = MDExNative.Comrak.parse_document!(@mixed_markdown, @mixed_options)

    assert document == %MDExNative.Comrak.Document{
             nodes: [
               %MDExNative.Comrak.Heading{
                 nodes: [
                   %MDExNative.Comrak.Text{
                     literal: "Release Notes",
                     sourcepos: %MDExNative.Comrak.Sourcepos{start: {1, 3}, end: {1, 15}}
                   }
                 ],
                 level: 1,
                 setext: false,
                 closed: false,
                 sourcepos: %MDExNative.Comrak.Sourcepos{start: {1, 1}, end: {1, 15}}
               },
               %MDExNative.Comrak.Paragraph{
                 nodes: [
                   %MDExNative.Comrak.Text{
                     literal: "Intro with ",
                     sourcepos: %MDExNative.Comrak.Sourcepos{start: {3, 1}, end: {3, 11}}
                   },
                   %MDExNative.Comrak.Strong{
                     nodes: [
                       %MDExNative.Comrak.Text{
                         literal: "bold",
                         sourcepos: %MDExNative.Comrak.Sourcepos{start: {3, 14}, end: {3, 17}}
                       }
                     ],
                     sourcepos: %MDExNative.Comrak.Sourcepos{start: {3, 12}, end: {3, 19}}
                   },
                   %MDExNative.Comrak.Text{
                     literal: ", ",
                     sourcepos: %MDExNative.Comrak.Sourcepos{start: {3, 20}, end: {3, 21}}
                   },
                   %MDExNative.Comrak.Emph{
                     nodes: [
                       %MDExNative.Comrak.Text{
                         literal: "emphasis",
                         sourcepos: %MDExNative.Comrak.Sourcepos{start: {3, 23}, end: {3, 30}}
                       }
                     ],
                     sourcepos: %MDExNative.Comrak.Sourcepos{start: {3, 22}, end: {3, 31}}
                   },
                   %MDExNative.Comrak.Text{
                     literal: ", ",
                     sourcepos: %MDExNative.Comrak.Sourcepos{start: {3, 32}, end: {3, 33}}
                   },
                   %MDExNative.Comrak.Link{
                     nodes: [
                       %MDExNative.Comrak.Text{
                         literal: "a link",
                         sourcepos: %MDExNative.Comrak.Sourcepos{start: {3, 35}, end: {3, 40}}
                       }
                     ],
                     url: "https://example.com",
                     title: "",
                     sourcepos: %MDExNative.Comrak.Sourcepos{start: {3, 34}, end: {3, 62}}
                   },
                   %MDExNative.Comrak.Text{
                     literal: ", and ",
                     sourcepos: %MDExNative.Comrak.Sourcepos{start: {3, 63}, end: {3, 68}}
                   },
                   %MDExNative.Comrak.Code{
                     num_backticks: 1,
                     literal: "inline code",
                     sourcepos: %MDExNative.Comrak.Sourcepos{start: {3, 69}, end: {3, 81}}
                   },
                   %MDExNative.Comrak.Text{
                     literal: ".",
                     sourcepos: %MDExNative.Comrak.Sourcepos{start: {3, 82}, end: {3, 82}}
                   }
                 ],
                 sourcepos: %MDExNative.Comrak.Sourcepos{start: {3, 1}, end: {3, 82}}
               },
               %MDExNative.Comrak.BlockQuote{
                 nodes: [
                   %MDExNative.Comrak.Paragraph{
                     nodes: [
                       %MDExNative.Comrak.Text{
                         literal: "A quote with nested content.",
                         sourcepos: %MDExNative.Comrak.Sourcepos{start: {5, 3}, end: {5, 30}}
                       }
                     ],
                     sourcepos: %MDExNative.Comrak.Sourcepos{start: {5, 3}, end: {5, 30}}
                   },
                   %MDExNative.Comrak.List{
                     nodes: [
                       %MDExNative.Comrak.ListItem{
                         nodes: [
                           %MDExNative.Comrak.Paragraph{
                             nodes: [
                               %MDExNative.Comrak.Text{
                                 literal: "quoted item",
                                 sourcepos: %MDExNative.Comrak.Sourcepos{
                                   start: {7, 5},
                                   end: {7, 15}
                                 }
                               }
                             ],
                             sourcepos: %MDExNative.Comrak.Sourcepos{start: {7, 5}, end: {7, 15}}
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
                         sourcepos: %MDExNative.Comrak.Sourcepos{start: {7, 3}, end: {7, 15}}
                       },
                       %MDExNative.Comrak.ListItem{
                         nodes: [
                           %MDExNative.Comrak.Paragraph{
                             nodes: [
                               %MDExNative.Comrak.Text{
                                 literal: "another quoted item",
                                 sourcepos: %MDExNative.Comrak.Sourcepos{
                                   start: {8, 5},
                                   end: {8, 23}
                                 }
                               }
                             ],
                             sourcepos: %MDExNative.Comrak.Sourcepos{start: {8, 5}, end: {8, 23}}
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
                         sourcepos: %MDExNative.Comrak.Sourcepos{start: {8, 3}, end: {8, 23}}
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
                     sourcepos: %MDExNative.Comrak.Sourcepos{start: {7, 3}, end: {8, 23}}
                   }
                 ],
                 sourcepos: %MDExNative.Comrak.Sourcepos{start: {5, 1}, end: {8, 23}}
               },
               %MDExNative.Comrak.List{
                 nodes: [
                   %MDExNative.Comrak.ListItem{
                     nodes: [
                       %MDExNative.Comrak.Paragraph{
                         nodes: [
                           %MDExNative.Comrak.Text{
                             literal: "first",
                             sourcepos: %MDExNative.Comrak.Sourcepos{start: {10, 4}, end: {10, 8}}
                           }
                         ],
                         sourcepos: %MDExNative.Comrak.Sourcepos{start: {10, 4}, end: {10, 8}}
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
                     sourcepos: %MDExNative.Comrak.Sourcepos{start: {10, 1}, end: {10, 8}}
                   },
                   %MDExNative.Comrak.ListItem{
                     nodes: [
                       %MDExNative.Comrak.Paragraph{
                         nodes: [
                           %MDExNative.Comrak.Text{
                             literal: "second",
                             sourcepos: %MDExNative.Comrak.Sourcepos{start: {11, 4}, end: {11, 9}}
                           }
                         ],
                         sourcepos: %MDExNative.Comrak.Sourcepos{start: {11, 4}, end: {11, 9}}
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
                     sourcepos: %MDExNative.Comrak.Sourcepos{start: {11, 1}, end: {11, 9}}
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
                 sourcepos: %MDExNative.Comrak.Sourcepos{start: {10, 1}, end: {11, 9}}
               },
               %MDExNative.Comrak.List{
                 nodes: [
                   %MDExNative.Comrak.TaskItem{
                     nodes: [
                       %MDExNative.Comrak.Paragraph{
                         nodes: [
                           %MDExNative.Comrak.Text{
                             literal: "shipped",
                             sourcepos: %MDExNative.Comrak.Sourcepos{
                               start: {13, 7},
                               end: {13, 13}
                             }
                           }
                         ],
                         sourcepos: %MDExNative.Comrak.Sourcepos{start: {13, 7}, end: {13, 13}}
                       }
                     ],
                     checked: true,
                     marker: "x",
                     sourcepos: %MDExNative.Comrak.Sourcepos{start: {13, 1}, end: {13, 13}}
                   },
                   %MDExNative.Comrak.TaskItem{
                     nodes: [
                       %MDExNative.Comrak.Paragraph{
                         nodes: [
                           %MDExNative.Comrak.Text{
                             literal: "pending",
                             sourcepos: %MDExNative.Comrak.Sourcepos{
                               start: {14, 7},
                               end: {14, 13}
                             }
                           }
                         ],
                         sourcepos: %MDExNative.Comrak.Sourcepos{start: {14, 7}, end: {14, 13}}
                       }
                     ],
                     checked: false,
                     marker: "",
                     sourcepos: %MDExNative.Comrak.Sourcepos{start: {14, 1}, end: {14, 13}}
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
                 sourcepos: %MDExNative.Comrak.Sourcepos{start: {13, 1}, end: {14, 13}}
               },
               %MDExNative.Comrak.CodeBlock{
                 nodes: [],
                 fenced: true,
                 fence_char: "`",
                 fence_length: 3,
                 fence_offset: 0,
                 info: "elixir",
                 literal: "IO.puts(\"hello\")\n",
                 closed: true,
                 sourcepos: %MDExNative.Comrak.Sourcepos{start: {16, 1}, end: {18, 3}}
               },
               %MDExNative.Comrak.Table{
                 nodes: [
                   %MDExNative.Comrak.TableRow{
                     nodes: [
                       %MDExNative.Comrak.TableCell{
                         nodes: [
                           %MDExNative.Comrak.Text{
                             literal: "Name",
                             sourcepos: %MDExNative.Comrak.Sourcepos{start: {20, 3}, end: {20, 6}}
                           }
                         ],
                         sourcepos: %MDExNative.Comrak.Sourcepos{start: {20, 2}, end: {20, 7}}
                       },
                       %MDExNative.Comrak.TableCell{
                         nodes: [
                           %MDExNative.Comrak.Text{
                             literal: "Value",
                             sourcepos: %MDExNative.Comrak.Sourcepos{
                               start: {20, 10},
                               end: {20, 14}
                             }
                           }
                         ],
                         sourcepos: %MDExNative.Comrak.Sourcepos{start: {20, 9}, end: {20, 15}}
                       }
                     ],
                     header: true,
                     sourcepos: %MDExNative.Comrak.Sourcepos{start: {20, 1}, end: {20, 16}}
                   },
                   %MDExNative.Comrak.TableRow{
                     nodes: [
                       %MDExNative.Comrak.TableCell{
                         nodes: [
                           %MDExNative.Comrak.Text{
                             literal: "one",
                             sourcepos: %MDExNative.Comrak.Sourcepos{start: {22, 3}, end: {22, 5}}
                           }
                         ],
                         sourcepos: %MDExNative.Comrak.Sourcepos{start: {22, 2}, end: {22, 7}}
                       },
                       %MDExNative.Comrak.TableCell{
                         nodes: [
                           %MDExNative.Comrak.Text{
                             literal: "1",
                             sourcepos: %MDExNative.Comrak.Sourcepos{
                               start: {22, 10},
                               end: {22, 10}
                             }
                           }
                         ],
                         sourcepos: %MDExNative.Comrak.Sourcepos{start: {22, 9}, end: {22, 15}}
                       }
                     ],
                     header: false,
                     sourcepos: %MDExNative.Comrak.Sourcepos{start: {22, 1}, end: {22, 16}}
                   },
                   %MDExNative.Comrak.TableRow{
                     nodes: [
                       %MDExNative.Comrak.TableCell{
                         nodes: [
                           %MDExNative.Comrak.Text{
                             literal: "two",
                             sourcepos: %MDExNative.Comrak.Sourcepos{start: {23, 3}, end: {23, 5}}
                           }
                         ],
                         sourcepos: %MDExNative.Comrak.Sourcepos{start: {23, 2}, end: {23, 7}}
                       },
                       %MDExNative.Comrak.TableCell{
                         nodes: [
                           %MDExNative.Comrak.Text{
                             literal: "2",
                             sourcepos: %MDExNative.Comrak.Sourcepos{
                               start: {23, 10},
                               end: {23, 10}
                             }
                           }
                         ],
                         sourcepos: %MDExNative.Comrak.Sourcepos{start: {23, 9}, end: {23, 15}}
                       }
                     ],
                     header: false,
                     sourcepos: %MDExNative.Comrak.Sourcepos{start: {23, 1}, end: {23, 16}}
                   }
                 ],
                 alignments: [:none, :none],
                 num_columns: 2,
                 num_rows: 3,
                 num_nonempty_cells: 6,
                 sourcepos: %MDExNative.Comrak.Sourcepos{start: {20, 1}, end: {23, 16}}
               }
             ],
             sourcepos: %MDExNative.Comrak.Sourcepos{start: {1, 1}, end: {23, 16}}
           }
  end

  test "document_to_html renders a mixed markdown document from the AST as markdown_to_html does" do
    markdown = @mixed_markdown
    options = @mixed_options
    document = MDExNative.Comrak.parse_document!(markdown, options)

    assert MDExNative.Comrak.document_to_html!(document, options) ==
             MDExNative.Comrak.markdown_to_html!(markdown, options)
  end

  test "parses deeply nested documents without crashing the NIF" do
    markdown = String.duplicate("> ", 5_000) <> "boom"
    assert %MDExNative.Comrak.Document{} = MDExNative.Comrak.parse_document!(markdown)
  end

  test "renders deeply nested manually constructed documents without crashing the NIF" do
    text = %MDExNative.Comrak.Text{literal: "boom"}

    nodes = [
      Enum.reduce(1..5_000, text, fn _, child ->
        %MDExNative.Comrak.BlockQuote{nodes: [child]}
      end)
    ]

    document = %MDExNative.Comrak.Document{nodes: nodes}

    assert is_binary(MDExNative.Comrak.document_to_html!(document))
  end

  test "document_to_html renders arbitrary escaped tag literals as text" do
    document = %Document{
      nodes: [
        %Paragraph{
          nodes: [%EscapedTag{literal: "<script>alert(1)</script>"}]
        }
      ]
    }

    assert MDExNative.Comrak.document_to_html!(document, render: [unsafe: true], sanitize: nil) ==
             "<p>&lt;script&gt;alert(1)&lt;/script&gt;</p>\n"
  end

  test "document_to_html preserves Comrak escaped tag delimiter tokens" do
    document = %Document{
      nodes: [
        %Paragraph{
          nodes: [
            %EscapedTag{
              literal: "|",
              nodes: [%MDExNative.Comrak.Text{literal: "spoiler"}]
            }
          ]
        }
      ]
    }

    assert MDExNative.Comrak.document_to_html!(document, render: [unsafe: true], sanitize: nil) ==
             "<p>|spoiler|</p>\n"
  end

  describe "escaped character spans" do
    @escaped_options [parse: [escaped_char_spans: true], render: [escaped_char_spans: true]]

    test "parse_document nests the escaped character in the declared :nodes field" do
      assert %Document{
               nodes: [
                 %Paragraph{
                   nodes: [
                     %Escaped{nodes: [%Text{literal: "*"}]},
                     %Text{literal: "escaped"},
                     %Escaped{nodes: [%Text{literal: "*"}]}
                   ]
                 }
               ]
             } = MDExNative.Comrak.parse_document!(~S(\*escaped\*), @escaped_options)
    end

    test "Escaped children survive struct reconstruction" do
      document = MDExNative.Comrak.parse_document!(~S(\*escaped\*), @escaped_options)
      escaped = document.nodes |> hd() |> Map.fetch!(:nodes) |> hd()

      rebuilt = struct(Escaped, Map.from_struct(escaped))

      assert rebuilt == escaped
      assert %Escaped{nodes: [%Text{literal: "*"}]} = rebuilt
    end

    test "document_to_commonmark writes the escaped character back" do
      document = MDExNative.Comrak.parse_document!(~S(\*escaped\*), @escaped_options)

      assert MDExNative.Comrak.document_to_commonmark!(document, @escaped_options) ==
               "\\*escaped\\*\n"
    end

    test "document_to_xml writes the escaped character inside its escaped element" do
      document = MDExNative.Comrak.parse_document!(~S(\*escaped\*), @escaped_options)
      xml = MDExNative.Comrak.document_to_xml!(document, @escaped_options)

      assert xml =~ ~r{<escaped>\s*<text xml:space="preserve">\*</text>\s*</escaped>}
      refute xml =~ "<escaped />"
    end

    @built_escaped_document %Document{
      nodes: [%Paragraph{nodes: [%Escaped{nodes: [%Text{literal: "*"}]}]}]
    }

    test "document_to_commonmark writes a manually built Escaped node" do
      assert MDExNative.Comrak.document_to_commonmark!(@built_escaped_document, @escaped_options) ==
               "\\*\n"
    end

    test "document_to_html renders a manually built Escaped node" do
      assert MDExNative.Comrak.document_to_html!(@built_escaped_document, @escaped_options) ==
               "<p><span data-escaped-char>*</span></p>\n"
    end
  end

  test "parses code fence info with language only" do
    assert MDExNative.Comrak.parse_code_fence_info("elixir") == %{
             language: "elixir",
             metadata: "",
             attributes: %{}
           }
  end

  test "raises when lumis is requested but no syntax highlighter is compiled" do
    error =
      assert_raise MDExNative.SyntaxHighlightError, fn ->
        MDExNative.Comrak.markdown_to_html!(@code_block_markdown,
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
    assert MDExNative.Comrak.markdown_to_html!(@code_block_markdown,
             syntax_highlight: [engine: :syntect, opts: [theme: "InspiredGitHub"]]
           ) =~ "syntax-highlighting"
  rescue
    # This NIF may be built without Syntect; the point is that `[theme: ...]`
    # never reaches Lumis's validation.
    error in MDExNative.SyntaxHighlightError -> assert error.message =~ "Syntect is not enabled."
  end

  test "parse_document returns an ok tuple" do
    {:ok, document} = MDExNative.Comrak.parse_document("# Hi")
    assert %Document{nodes: [%Heading{}]} = document
  end

  test "markdown_to_html returns an ok tuple" do
    assert MDExNative.Comrak.markdown_to_html("# Hi") == {:ok, "<h1>Hi</h1>\n"}
  end

  test "markdown_to_xml returns an ok tuple" do
    assert {:ok, "<?xml" <> _} = MDExNative.Comrak.markdown_to_xml("# Hi")
  end

  test "document_to_html returns an ok tuple" do
    {:ok, document} = MDExNative.Comrak.parse_document("# Hi")
    assert MDExNative.Comrak.document_to_html(document) == {:ok, "<h1>Hi</h1>\n"}
  end

  test "document_to_xml returns an ok tuple" do
    {:ok, document} = MDExNative.Comrak.parse_document("# Hi")
    assert {:ok, "<?xml" <> _} = MDExNative.Comrak.document_to_xml(document)
  end

  test "document_to_commonmark returns an ok tuple" do
    {:ok, document} = MDExNative.Comrak.parse_document("# Hi")
    assert MDExNative.Comrak.document_to_commonmark(document) == {:ok, "# Hi\n"}
  end

  for engine <- [:lumis, :syntect] do
    @engine engine

    test "markdown_to_html returns an error tuple for #{engine} without a compiled highlighter" do
      options = [syntax_highlight: [engine: @engine]]

      assert {:error, %MDExNative.SyntaxHighlightError{message: message}} =
               MDExNative.Comrak.markdown_to_html(@code_block_markdown, options)

      assert message =~ "is not enabled."
    end

    test "document_to_html returns an error tuple for #{engine} without a compiled highlighter" do
      options = [syntax_highlight: [engine: @engine]]

      assert {:error, %MDExNative.SyntaxHighlightError{}} =
               MDExNative.Comrak.document_to_html(
                 MDExNative.Comrak.parse_document!(@code_block_markdown),
                 options
               )
    end
  end

  test "raises when syntect is requested but no syntax highlighter is compiled" do
    error =
      assert_raise MDExNative.SyntaxHighlightError, fn ->
        MDExNative.Comrak.markdown_to_html!(@code_block_markdown,
          syntax_highlight: [engine: :syntect]
        )
      end

    assert error.message =~ "Syntect is not enabled."
    assert error.message =~ "config :mdex_native, syntax_highlighter: :syntect"
  end

  test "does not syntax highlight when syntax_highlight is absent" do
    assert MDExNative.Comrak.markdown_to_html!(@code_block_markdown) ==
             "<pre><code class=\"language-elixir\">IO.puts(&quot;Hello&quot;)\n</code></pre>\n"
  end

  test "does not syntax highlight when syntax_highlight is nil" do
    assert MDExNative.Comrak.markdown_to_html!(@code_block_markdown, syntax_highlight: nil) ==
             "<pre><code class=\"language-elixir\">IO.puts(&quot;Hello&quot;)\n</code></pre>\n"
  end

  test "does not syntax highlight when syntax_highlight is false" do
    assert MDExNative.Comrak.markdown_to_html!(@code_block_markdown, syntax_highlight: false) ==
             "<pre><code class=\"language-elixir\">IO.puts(&quot;Hello&quot;)\n</code></pre>\n"
  end

  # What MDEx 0.14.1 sends after `Lumis.rust_options!/1` from Lumis 0.10.
  describe "legacy_syntax_highlight/1" do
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
               MDExNative.Comrak.legacy_syntax_highlight(@lumis_wire)

      assert opts[:theme] == "dracula"
      assert opts[:pre_attrs] == [{"id", "x"}]
      assert opts[:highlight_lines] == %{lines: [1, 3..9//2], style: "color: red", class: nil}
      assert opts[:header] == %{open_tag: "<div>", close_tag: "</div>"}
    end

    test "reads a Lumis 0.10 theme struct back into the theme a caller writes" do
      theme = %{__struct__: Lumis.Theme, name: "dracula"}
      wire = @lumis_wire

      assert %{opts: %{formatter: {:html_inline, opts}}} =
               MDExNative.Comrak.legacy_syntax_highlight(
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
               MDExNative.Comrak.legacy_syntax_highlight(wire)

      assert highlight_lines == %{lines: [2], class: "l-highlighted"}
    end

    test "reads multi-theme ids" do
      theme = %{__struct__: Lumis.Theme, name: "github_light"}

      assert %{opts: %{formatter: {:html_multi_themes, [themes: [light: ^theme]]}}} =
               MDExNative.Comrak.legacy_syntax_highlight(%{
                 opts: %{formatter: {:html_multi_themes, %{themes: %{"light" => theme}}}}
               })
    end

    test "reads a terminal background" do
      assert %{opts: %{formatter: {:terminal, [background: "#ffffff"]}}} =
               MDExNative.Comrak.legacy_syntax_highlight(%{
                 opts: %{formatter: {:terminal, %{background: {:string, "#ffffff"}}}}
               })
    end

    test "reads the wire format inside a keyword :syntax_highlight too" do
      # `syntax_highlight: [engine: :lumis, opts: Lumis.rust_options!(...)]`
      wire = %{
        formatter: {:html_inline, %{theme: {:string, "dracula"}, pre_attrs: [{"id", "x"}]}}
      }

      options = MDExNative.Comrak.legacy_syntax_highlight(%{engine: :lumis, opts: wire})
      assert %{opts: %{formatter: {:html_inline, opts}}} = options
      assert Enum.sort(opts) == [pre_attrs: [{"id", "x"}], theme: "dracula"]
    end

    test "leaves options in the shape a caller writes alone" do
      options = %{engine: :syntect, opts: %{theme: "Catppuccin Macchiato"}}
      assert MDExNative.Comrak.legacy_syntax_highlight(options) == options
    end
  end
end
