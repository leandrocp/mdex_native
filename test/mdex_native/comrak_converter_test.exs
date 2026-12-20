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

  test "both structs of every pair have the same keys" do
    pairs = ComrakConverter.pairs()

    assert length(pairs) == 60

    for {comrak, mdex} <- pairs do
      assert comrak |> struct() |> Map.keys() |> Enum.sort() ==
               mdex |> struct() |> Map.keys() |> Enum.sort(),
             "#{inspect(comrak)} and #{inspect(mdex)}"
    end
  end

  test "a document with every node struct converts to MDExNative.Comrak and back unchanged" do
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

    document = %{nodes: nodes, sourcepos: sourcepos}
    comrak = ComrakConverter.to_comrak(document)

    assert %MDExNative.Comrak.Document{sourcepos: %MDExNative.Comrak.Sourcepos{start: {1, 2}}} =
             comrak

    for node <- comrak.nodes do
      assert node.__struct__ |> Module.split() |> Enum.take(2) == ["MDExNative", "Comrak"]

      assert [%MDExNative.Comrak.Text{sourcepos: %MDExNative.Comrak.Sourcepos{}}] =
               Map.get(node, :nodes, [%MDExNative.Comrak.Text{}])
    end

    assert ComrakConverter.from_comrak(comrak) == document
  end

  test "parse_document of MDExNative.Comrak returns the nodes of MDExNative converted" do
    {:ok, document} = MDExNative.parse_document(@markdown, @options)
    {:ok, comrak} = MDExNative.Comrak.parse_document(@markdown, @options)

    assert length(document.nodes) > 15
    assert ComrakConverter.to_comrak(document) == comrak
    assert ComrakConverter.from_comrak(comrak) == document

    assert MDExNative.Comrak.document_to_html!(comrak, @options) ==
             MDExNative.markdown_to_html!(@markdown, @options)

    assert MDExNative.Comrak.document_to_commonmark!(comrak, @options) ==
             MDExNative.document_to_commonmark!(document, @options)

    assert MDExNative.Comrak.document_to_xml!(comrak, @options) ==
             MDExNative.markdown_to_xml!(@markdown, @options)
  end

  test "a nested MDExNative.Comrak.Document renders as a document" do
    paragraph = %MDExNative.Comrak.Paragraph{nodes: [%MDExNative.Comrak.Text{literal: "inside"}]}
    nested = %MDExNative.Comrak.Document{nodes: [%MDExNative.Comrak.Document{nodes: [paragraph]}]}

    assert %{nodes: [%{__struct__: MDEx.Document, nodes: [%MDEx.Paragraph{}]}]} =
             ComrakConverter.from_comrak(nested)

    assert MDExNative.Comrak.document_to_html!(nested) == "<p>inside</p>\n"
    assert ComrakConverter.to_comrak(ComrakConverter.from_comrak(nested)) == nested
  end

  test "errors of MDExNative.Comrak are the deprecated MDExNative exceptions" do
    assert {:error, %MDExNative.InvalidInputError{reason: :invalid_utf8}} =
             MDExNative.Comrak.markdown_to_html(<<255>>)

    assert {:error, %MDEx.InvalidInputError{reason: :invalid_utf8}} =
             MDExNative.markdown_to_html(<<255>>)

    bad = %MDExNative.Comrak.Document{nodes: [%MDExNative.Comrak.Text{literal: nil}]}

    assert {:error, %MDExNative.InvalidInputError{reason: :invalid_document}} =
             MDExNative.Comrak.document_to_html(bad)

    assert {:error, %MDEx.DecodeError{}} =
             MDExNative.document_to_html(ComrakConverter.from_comrak(bad))

    assert {:error, %NimbleOptions.ValidationError{}} =
             MDExNative.Comrak.markdown_to_html("a", unknown: true)

    slow = String.duplicate("[a](", 200_000)

    assert {:error, %MDExNative.ParseTimeExceededError{parse_time: 1}} =
             MDExNative.Comrak.parse_document(slow, budget: [parse_time: 1])

    assert {:error, %MDExNative.ParseMemoryExceededError{parse_memory: 1_000}} =
             MDExNative.Comrak.parse_document("# a", budget: [parse_memory: 1_000])

    assert {:error, %MDExNative.SyntaxHighlightError{message: message}} =
             MDExNative.Comrak.markdown_to_html("```rust\nfn x() {}\n```",
               syntax_highlight: [engine: :syntect]
             )

    assert {:error, %MDEx.SyntaxHighlightError{message: ^message}} =
             MDExNative.markdown_to_html("```rust\nfn x() {}\n```",
               syntax_highlight: [engine: :syntect]
             )
  end
end
