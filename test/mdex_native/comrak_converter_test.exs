defmodule MDExNative.ComrakConverterTest do
  use ExUnit.Case, async: true

  alias MDExNative.ComrakConverter

  @markdown """
  ---
  title: all
  ---

  # Heading {#id .class}

  > [!NOTE]
  > alert

  > quote with **strong**, *emph*, ~~del~~, ==mark==, ++ins++, ^sup^, ~sub~, __under__, ||spoiler||, `code`, $x$, :rocket:, [[wiki]]

  - [x] task
  - item\\
    break

  1. one

  term
  : details

  | a | b |
  |---|---|
  | 1 | 2 |

  +---+---+
  | a | b |
  +===+===+
  | 1 | 2 |
  +---+---+

  ```elixir {.x}
  :ok
  ```

  $$
  x
  $$

  <div>html</div>

  Text<span>inline</span> with [link](https://x.y "t") and ![img](a.png) and a footnote[^1] ^block

  [^1]: note

  >>>
  multiline
  >>>

  -# subtext

  > [!info]- Callout
  > body

  %%comment%% and %%
  multi
  %%

  [label]: https://example.com

  ***
  """

  @options [
    extension: [
      front_matter_delimiter: "---",
      header_attributes: true,
      alerts: true,
      strikethrough: true,
      highlight: true,
      insert: true,
      superscript: true,
      subscript: true,
      underline: true,
      spoiler: true,
      math_dollars: true,
      math_dollars_block: true,
      shortcodes: true,
      wikilinks_title_after_pipe: true,
      tasklist: true,
      description_lists: true,
      table: true,
      grid_table: true,
      fenced_code_attributes: true,
      footnotes: true,
      ofm_block_ids: true,
      multiline_block_quotes: true,
      subtext: true,
      ofm_callouts: true,
      ofm_comments: true
    ],
    parse: [leave_link_reference_definitions: true],
    render: [unsafe: true]
  ]

  test "pairs has 60 pairs" do
    pairs = ComrakConverter.pairs()

    assert length(pairs) == 60
  end

  for {comrak, mdex} <- ComrakConverter.pairs() do
    @comrak comrak
    @mdex mdex

    test "#{inspect(comrak)} and #{inspect(mdex)} have the same keys" do
      assert @comrak |> struct() |> Map.keys() |> Enum.sort() ==
               @mdex |> struct() |> Map.keys() |> Enum.sort(),
             "#{inspect(@comrak)} and #{inspect(@mdex)}"
    end
  end

  describe "a document with every node struct" do
    setup do
      sourcepos = %MDEx.Sourcepos{start: {1, 2}, end: {3, 4}}

      nodes =
        for {_comrak, mdex} <- ComrakConverter.pairs(),
            mdex not in [MDEx.Sourcepos, MDEx.Attributes, MDEx.GridTableColumn] do
          mdex
          |> struct()
          |> Map.replace(:sourcepos, sourcepos)
          |> Map.replace(:attrs, %MDEx.Attributes{id: "id", classes: ["c"], pairs: [{"k", "v"}]})
          |> Map.replace(:columns, [%MDEx.GridTableColumn{}])
          |> Map.replace(:nodes, [%MDEx.Text{literal: "child", sourcepos: sourcepos}])
        end

      %{document: %{nodes: nodes, sourcepos: sourcepos}}
    end

    test "converts the document to a MDExNative.Comrak.Document", %{document: document} do
      comrak = ComrakConverter.to_comrak(document)

      assert %MDExNative.Comrak.Document{sourcepos: %MDExNative.Comrak.Sourcepos{start: {1, 2}}} =
               comrak
    end

    for {mdex, index} <-
          ComrakConverter.pairs()
          |> Enum.map(fn {_comrak, mdex} -> mdex end)
          |> Enum.reject(&(&1 in [MDEx.Sourcepos, MDEx.Attributes, MDEx.GridTableColumn]))
          |> Enum.with_index() do
      @index index

      test "converts the #{inspect(mdex)} node to a MDExNative.Comrak struct", %{
        document: document
      } do
        comrak = ComrakConverter.to_comrak(document)
        node = Enum.at(comrak.nodes, @index)

        assert node.__struct__ |> Module.split() |> Enum.take(2) == ["MDExNative", "Comrak"]

        assert [%MDExNative.Comrak.Text{sourcepos: %MDExNative.Comrak.Sourcepos{}}] =
                 Map.get(node, :nodes, [%MDExNative.Comrak.Text{}])
      end
    end

    test "converts to MDExNative.Comrak and back unchanged", %{document: document} do
      comrak = ComrakConverter.to_comrak(document)

      assert ComrakConverter.from_comrak(comrak) == document
    end
  end

  describe "parse_document of MDExNative.Comrak" do
    setup do
      {:ok, document} = MDExNative.parse_document(@markdown, @options)
      {:ok, comrak} = MDExNative.Comrak.parse_document(@markdown, @options)

      %{document: document, comrak: comrak}
    end

    test "returns the nodes of MDExNative converted by to_comrak", %{
      document: document,
      comrak: comrak
    } do
      assert length(document.nodes) > 15
      assert ComrakConverter.to_comrak(document) == comrak
    end

    test "returns nodes that from_comrak converts to the nodes of MDExNative", %{
      document: document,
      comrak: comrak
    } do
      assert ComrakConverter.from_comrak(comrak) == document
    end

    test "returns nodes that document_to_html! renders as MDExNative.to_html! does", %{
      comrak: comrak
    } do
      assert MDExNative.Comrak.document_to_html!(comrak, @options) ==
               MDExNative.to_html!(@markdown, @options) <> "\n"
    end

    test "returns nodes that document_to_commonmark! renders as MDExNative.to_markdown! does", %{
      document: document,
      comrak: comrak
    } do
      assert MDExNative.Comrak.document_to_commonmark!(comrak, @options) ==
               MDExNative.to_markdown!(document, @options) <> "\n"
    end

    test "returns nodes that document_to_xml! renders as MDExNative.to_xml! does", %{
      comrak: comrak
    } do
      assert MDExNative.Comrak.document_to_xml!(comrak, @options) ==
               MDExNative.to_xml!(@markdown, @options) <> "\n"
    end
  end

  describe "a nested MDExNative.Comrak.Document" do
    setup do
      paragraph = %MDExNative.Comrak.Paragraph{
        nodes: [%MDExNative.Comrak.Text{literal: "inside"}]
      }

      nested = %MDExNative.Comrak.Document{
        nodes: [%MDExNative.Comrak.Document{nodes: [paragraph]}]
      }

      %{nested: nested}
    end

    test "converts to a nested MDEx.Document", %{nested: nested} do
      assert %{nodes: [%{__struct__: MDEx.Document, nodes: [%MDEx.Paragraph{}]}]} =
               ComrakConverter.from_comrak(nested)
    end

    test "renders as a document", %{nested: nested} do
      assert MDExNative.Comrak.document_to_html!(nested) == "<p>inside</p>\n"
    end

    test "converts to MDEx and back unchanged", %{nested: nested} do
      assert ComrakConverter.to_comrak(ComrakConverter.from_comrak(nested)) == nested
    end
  end

  describe "errors" do
    @bad_document %MDExNative.Comrak.Document{nodes: [%MDExNative.Comrak.Text{literal: nil}]}
    @rust_markdown "```rust\nfn x() {}\n```"

    test "MDExNative.Comrak returns the deprecated MDExNative.InvalidInputError for invalid UTF-8" do
      assert {:error, %MDExNative.InvalidInputError{reason: :invalid_utf8}} =
               MDExNative.Comrak.markdown_to_html(<<255>>)
    end

    test "MDExNative returns MDEx.InvalidInputError for invalid UTF-8" do
      assert {:error, %MDEx.InvalidInputError{reason: :invalid_utf8}} =
               MDExNative.to_html(<<255>>)
    end

    test "MDExNative.Comrak returns the deprecated MDExNative.InvalidInputError for a document it cannot decode" do
      assert {:error, %MDExNative.InvalidInputError{reason: :invalid_document}} =
               MDExNative.Comrak.document_to_html(@bad_document)
    end

    test "MDExNative returns MDEx.DecodeError for the converted document it cannot decode" do
      assert {:error, %MDEx.DecodeError{}} =
               MDExNative.to_html(ComrakConverter.from_comrak(@bad_document))
    end

    test "MDExNative.Comrak returns NimbleOptions.ValidationError for an unknown option" do
      assert {:error, %NimbleOptions.ValidationError{}} =
               MDExNative.Comrak.markdown_to_html("a", unknown: true)
    end

    test "MDExNative.Comrak returns the deprecated MDExNative.ParseTimeExceededError past the time limit" do
      slow = String.duplicate("[a](", 200_000)

      assert {:error, %MDExNative.ParseTimeExceededError{parse_time: 1}} =
               MDExNative.Comrak.parse_document(slow, budget: [parse_time: 1])
    end

    test "MDExNative.Comrak returns the deprecated MDExNative.ParseMemoryExceededError past the memory limit" do
      assert {:error, %MDExNative.ParseMemoryExceededError{parse_memory: 1_000}} =
               MDExNative.Comrak.parse_document("# a", budget: [parse_memory: 1_000])
    end

    test "MDExNative.Comrak returns the deprecated MDExNative.SyntaxHighlightError for a highlighter that is not compiled" do
      assert {:error, %MDExNative.SyntaxHighlightError{}} =
               MDExNative.Comrak.markdown_to_html(@rust_markdown,
                 syntax_highlight: [engine: :syntect]
               )
    end

    test "MDExNative returns MDEx.SyntaxHighlightError with the message of MDExNative.Comrak" do
      {:error, %MDExNative.SyntaxHighlightError{message: message}} =
        MDExNative.Comrak.markdown_to_html(@rust_markdown,
          syntax_highlight: [engine: :syntect]
        )

      assert {:error, %MDEx.SyntaxHighlightError{message: ^message}} =
               MDExNative.to_html(@rust_markdown,
                 syntax_highlight: [engine: :syntect]
               )
    end
  end
end
