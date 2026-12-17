defmodule MDExNative.ComrakConverter do
  @moduledoc false

  @names ~w(
    Alert Attributes BlockDirective BlockId BlockQuote Callout CalloutTitle Code CodeBlock CommentInline DescriptionDetails
    DescriptionItem DescriptionList DescriptionTerm Emph Escaped EscapedTag FootnoteDefinition FootnoteReference FrontMatter
    GridTable GridTableCell GridTableColumn GridTableRow Heading HeexBlock HeexInline Highlight HtmlBlock HtmlInline Image
    Insert LineBreak Link LinkReferenceDefinition List ListItem Math MathBlock MultilineBlockQuote MultilineComment
    Paragraph Raw ShortCode SoftBreak Sourcepos SpoileredText Strikethrough Strong Subscript Subtext Superscript Table
    TableCell TableRow TaskItem Text ThematicBreak Underline WikiLink
  )a

  @nested [:nodes, :sourcepos, :attrs, :columns]

  @typep value ::
           struct()
           | [value()]
           | %{optional(atom()) => value()}
           | String.t()
           | atom()
           | number()
           | tuple()

  @spec pairs() :: [{module(), module()}]
  def pairs,
    do:
      for(name <- @names, do: {Module.concat(MDExNative.Comrak, name), Module.concat(MDEx, name)})

  @spec to_comrak(MDEx.Parser.document()) :: MDExNative.Comrak.Document.t()
  def to_comrak(%{nodes: nodes, sourcepos: sourcepos}),
    do: %MDExNative.Comrak.Document{
      nodes: convert(nodes, :to_comrak),
      sourcepos: convert(sourcepos, :to_comrak)
    }

  @spec from_comrak(MDExNative.Comrak.Document.t()) :: MDEx.Parser.document()
  def from_comrak(%MDExNative.Comrak.Document{nodes: nodes, sourcepos: sourcepos}),
    do: %{nodes: convert(nodes, :from_comrak), sourcepos: convert(sourcepos, :from_comrak)}

  @spec convert(value(), :to_comrak | :from_comrak) :: value()
  defp convert(nodes, direction) when is_list(nodes), do: convert_list(nodes, direction)

  defp convert(%MDExNative.Comrak.Document{nodes: nodes, sourcepos: sourcepos}, :from_comrak),
    do: %{
      __struct__: MDEx.Document,
      nodes: convert(nodes, :from_comrak),
      sourcepos: convert(sourcepos, :from_comrak)
    }

  defp convert(%{__struct__: MDEx.Document, nodes: nodes, sourcepos: sourcepos}, :to_comrak),
    do: %MDExNative.Comrak.Document{
      nodes: convert(nodes, :to_comrak),
      sourcepos: convert(sourcepos, :to_comrak)
    }

  for name <- @names,
      {source, target, direction} <- [
        {Module.concat(MDEx, name), Module.concat(MDExNative.Comrak, name), :to_comrak},
        {Module.concat(MDExNative.Comrak, name), Module.concat(MDEx, name), :from_comrak}
      ] do
    keys = source |> struct() |> Map.keys() |> Enum.sort()

    unless keys == target |> struct() |> Map.keys() |> Enum.sort() do
      raise CompileError,
        description: "#{inspect(source)} and #{inspect(target)} have different keys"
    end

    node = Macro.var(:node, __MODULE__)

    pattern =
      {:%{}, [],
       [
         {:__struct__, source}
         | for(key <- keys, key != :__struct__, do: {key, Macro.var(:_, nil)})
       ]}

    updates =
      for key <- @nested,
          key in keys,
          do: {key, quote(do: convert(unquote(node).unquote(key), unquote(direction)))}

    defp convert(unquote(pattern) = unquote(node), unquote(direction))
         when map_size(unquote(node)) == unquote(length(keys)),
         do: unquote({:%{}, [], [{:|, [], [node, [{:__struct__, target} | updates]]}]})

    defp convert(%unquote(source){} = node, unquote(direction)) do
      Enum.reduce(unquote(@nested), %{node | __struct__: unquote(target)}, fn key, node ->
        case node do
          %{^key => value} -> %{node | key => convert(value, unquote(direction))}
          _missing -> node
        end
      end)
    end
  end

  defp convert(value, _direction), do: value

  @spec convert_list([value()], :to_comrak | :from_comrak) :: [value()]
  defp convert_list([node | rest], direction),
    do: [convert(node, direction) | convert_list(rest, direction)]

  defp convert_list(tail, _direction), do: tail
end
