defmodule MDExNative.Comrak.Sourcepos do
  @moduledoc deprecated: "Use MDEx.Sourcepos instead."
  @moduledoc """
  Source position information for AST nodes.

  Positions are represented as one-based `{line, column}` tuples. They refer to
  the original Markdown source and are not updated when a document is modified
  programmatically.

  See Comrak's [`Sourcepos`](https://docs.rs/comrak/latest/comrak/nodes/struct.Sourcepos.html).
  """

  @type t :: %__MODULE__{
          start: {pos_integer(), pos_integer()},
          end: {pos_integer(), pos_integer()}
        }
  defstruct start: {0, 0}, end: {0, 0}
end

defmodule MDExNative.Comrak.Attributes do
  @moduledoc deprecated: "Use MDEx.Attributes instead."
  @moduledoc """
  Attributes attached to supported Markdown nodes.

  Attribute extensions can add an ID, CSS classes, and arbitrary key-value pairs.
  """

  @type t :: %__MODULE__{
          id: String.t() | nil,
          classes: [String.t()],
          pairs: [{String.t(), String.t()}]
        }
  defstruct id: nil, classes: [], pairs: []
end

defmodule MDExNative.Comrak.Document do
  @moduledoc deprecated: "Use MDEx.Document instead."
  @moduledoc """
  Root of a parsed Comrak Markdown document.

  A document contains the block and inline nodes produced by
  `MDExNative.Comrak.parse_document/2`. Nodes containing child nodes expose
  them through their `:nodes` field, while every parsed node includes its
  original `MDExNative.Comrak.Sourcepos`.

  ## Example

      MDExNative.Comrak.parse_document!("# Hello")
      %MDExNative.Comrak.Document{
        nodes: [
          %MDExNative.Comrak.Heading{
            nodes: [%MDExNative.Comrak.Text{literal: "Hello"}],
            level: 1
          }
        ]
      }

  Documents may be built or changed using the node structs in the
  `MDExNative.Comrak` namespace, then rendered with
  `MDExNative.Comrak.document_to_html/2`,
  `MDExNative.Comrak.document_to_commonmark/2`, or
  `MDExNative.Comrak.document_to_xml/2`.
  """

  @type t :: %__MODULE__{
          nodes: [MDExNative.Comrak.ast_node()],
          sourcepos: MDExNative.Comrak.Sourcepos.t()
        }
  defstruct nodes: [], sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.FrontMatter do
  @moduledoc deprecated: "Use MDEx.FrontMatter instead."
  @moduledoc """
  Document metadata.
  """

  @type t :: %__MODULE__{literal: String.t(), sourcepos: MDExNative.Comrak.Sourcepos.t()}
  defstruct literal: "", sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.BlockQuote do
  @moduledoc deprecated: "Use MDEx.BlockQuote instead."
  @moduledoc """
  A block quote marker.

  Spec: https://github.github.com/gfm/#block-quotes
  """

  @type t :: %__MODULE__{
          nodes: [MDExNative.Comrak.ast_node()],
          sourcepos: MDExNative.Comrak.Sourcepos.t()
        }
  defstruct nodes: [], sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.List do
  @moduledoc deprecated: "Use MDEx.List instead."
  @moduledoc """
  A List that contains `MDExNative.Comrak.ListItem`.

  Spec: https://github.github.com/gfm/#lists
  """

  @type t :: %__MODULE__{
          nodes: [MDExNative.Comrak.ast_node()],
          list_type: :bullet | :ordered,
          marker_offset: non_neg_integer(),
          padding: non_neg_integer(),
          start: non_neg_integer(),
          delimiter: :period | :paren,
          bullet_char: String.t(),
          tight: boolean(),
          is_task_list: boolean()
        }
  defstruct nodes: [],
            list_type: :bullet,
            marker_offset: 0,
            padding: 2,
            start: 1,
            delimiter: :period,
            bullet_char: "-",
            tight: true,
            is_task_list: false,
            sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.ListItem do
  @moduledoc deprecated: "Use MDEx.ListItem instead."
  @moduledoc """
  A List Item of a `MDExNative.Comrak.List`.

  Spec: https://github.github.com/gfm/#list-items
  """

  @type t :: %__MODULE__{
          nodes: [MDExNative.Comrak.ast_node()],
          list_type: :bullet | :ordered,
          marker_offset: non_neg_integer(),
          padding: non_neg_integer(),
          start: non_neg_integer(),
          delimiter: :period | :paren,
          bullet_char: String.t(),
          tight: boolean(),
          is_task_list: boolean()
        }
  defstruct nodes: [],
            list_type: :bullet,
            marker_offset: 0,
            padding: 2,
            start: 1,
            delimiter: :period,
            bullet_char: "-",
            tight: true,
            is_task_list: false,
            sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.DescriptionList do
  @moduledoc deprecated: "Use MDEx.DescriptionList instead."
  @moduledoc """
  A description list.
  """

  @type t :: %__MODULE__{nodes: [MDExNative.Comrak.ast_node()]}
  defstruct nodes: [], sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.DescriptionItem do
  @moduledoc deprecated: "Use MDEx.DescriptionItem instead."
  @moduledoc """
  A description item of a description list.

  See `MDExNative.Comrak.DescriptionList`
  """

  @type t :: %__MODULE__{
          nodes: [MDExNative.Comrak.ast_node()],
          marker_offset: non_neg_integer(),
          padding: non_neg_integer(),
          tight: boolean()
        }
  defstruct nodes: [],
            marker_offset: 0,
            padding: 0,
            tight: false,
            sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.DescriptionTerm do
  @moduledoc deprecated: "Use MDEx.DescriptionTerm instead."
  @moduledoc """
  A description term of a description item.

  See `MDExNative.Comrak.DescriptionList`
  """

  @type t :: %__MODULE__{nodes: [MDExNative.Comrak.ast_node()]}
  defstruct nodes: [], sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.DescriptionDetails do
  @moduledoc deprecated: "Use MDEx.DescriptionDetails instead."
  @moduledoc """
  Description details of a description item.

  See `MDExNative.Comrak.DescriptionList`
  """

  @type t :: %__MODULE__{nodes: [MDExNative.Comrak.ast_node()]}
  defstruct nodes: [], sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.CodeBlock do
  @moduledoc deprecated: "Use MDEx.CodeBlock instead."
  @moduledoc """
  A code block, fenced or indented.

  Spec: https://github.github.com/gfm/#fenced-code-blocks and https://github.github.com/gfm/#indented-code-blocks
  """

  @type t :: %__MODULE__{
          nodes: [MDExNative.Comrak.ast_node()],
          fenced: boolean(),
          fence_char: String.t(),
          fence_length: non_neg_integer(),
          fence_offset: non_neg_integer(),
          info: String.t(),
          literal: String.t(),
          closed: boolean(),
          attrs: MDExNative.Comrak.Attributes.t() | nil
        }
  defstruct nodes: [],
            fenced: true,
            fence_char: "`",
            fence_length: 3,
            fence_offset: 0,
            info: "",
            literal: "",
            closed: true,
            attrs: nil,
            sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.HtmlBlock do
  @moduledoc deprecated: "Use MDEx.HtmlBlock instead."
  @moduledoc """
  A HTML block.

  Spec: https://github.github.com/gfm/#html-blocks
  """

  @type t :: %__MODULE__{
          nodes: [MDExNative.Comrak.ast_node()],
          block_type: non_neg_integer(),
          literal: String.t()
        }
  defstruct nodes: [], block_type: 0, literal: "", sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.Paragraph do
  @moduledoc deprecated: "Use MDEx.Paragraph instead."
  @moduledoc """
  A paragraph that contains nodes.

  Spec: https://github.github.com/gfm/#paragraphs
  """

  @type t :: %__MODULE__{nodes: [MDExNative.Comrak.ast_node()]}
  defstruct nodes: [], sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.Heading do
  @moduledoc deprecated: "Use MDEx.Heading instead."
  @moduledoc """
  A heading, either ATX or setext.

  ATX is the most common heading, a line starting with 1-6 `#` characters,
  and setext is represented as one or more lines followed by a heading underline as `===` or `---`.

  Spec: https://github.github.com/gfm/#atx-headings and https://github.github.com/gfm/#setext-headings
  """

  @type t :: %__MODULE__{
          nodes: [MDExNative.Comrak.ast_node()],
          level: pos_integer(),
          setext: boolean(),
          closed: boolean(),
          attrs: MDExNative.Comrak.Attributes.t() | nil
        }
  defstruct nodes: [],
            level: 1,
            setext: false,
            closed: false,
            attrs: nil,
            sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.ThematicBreak do
  @moduledoc deprecated: "Use MDEx.ThematicBreak instead."
  @moduledoc """
  A break between lines.

  Spec: https://github.github.com/gfm/#thematic-breaks
  """

  @type t :: %__MODULE__{}
  defstruct sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.FootnoteDefinition do
  @moduledoc deprecated: "Use MDEx.FootnoteDefinition instead."
  @moduledoc """
  A footnote definition.
  """

  @type t :: %__MODULE__{
          nodes: [MDExNative.Comrak.ast_node()],
          name: String.t(),
          total_references: non_neg_integer()
        }
  defstruct nodes: [], name: "", total_references: 0, sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.FootnoteReference do
  @moduledoc deprecated: "Use MDEx.FootnoteReference instead."
  @moduledoc """
  The reference to a footnote.
  """

  @type t :: %__MODULE__{
          name: String.t(),
          ref_num: non_neg_integer(),
          ix: non_neg_integer(),
          texts: [{String.t(), non_neg_integer()}]
        }
  defstruct name: "", ref_num: nil, ix: nil, texts: [], sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.Table do
  @moduledoc deprecated: "Use MDEx.Table instead."
  @moduledoc """
  A table with rows and columns.

  Spec: https://github.github.com/gfm/#tables-extension-
  """

  @type t :: %__MODULE__{
          nodes: [MDExNative.Comrak.ast_node()],
          alignments: [:none | :left | :right | :center],
          num_columns: non_neg_integer(),
          num_rows: non_neg_integer(),
          num_nonempty_cells: non_neg_integer()
        }
  defstruct nodes: [],
            alignments: [],
            num_columns: 0,
            num_rows: 0,
            num_nonempty_cells: 0,
            sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.TableRow do
  @moduledoc deprecated: "Use MDEx.TableRow instead."
  @moduledoc """
  A table row.

  See `MDExNative.Comrak.Table`
  """

  @type t :: %__MODULE__{nodes: [MDExNative.Comrak.ast_node()], header: boolean()}
  defstruct nodes: [], header: false, sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.TableCell do
  @moduledoc deprecated: "Use MDEx.TableCell instead."
  @moduledoc """
  A table cell inside a table row.

  See `MDExNative.Comrak.Table`
  """

  @type t :: %__MODULE__{nodes: [MDExNative.Comrak.ast_node()]}
  defstruct nodes: [], sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.GridTable do
  @moduledoc deprecated: "Use MDEx.GridTable instead."
  @moduledoc """
  A Pandoc-style grid table, enabled with `extension: [grid_table: true]`.

  Its children are `MDExNative.Comrak.GridTableRow`s. `columns` holds one
  `MDExNative.Comrak.GridTableColumn` per column. `render: [grid_table_widths: true]`
  writes a `<colgroup>` with each column's share of the total width, as a percentage.
  `render: [grid_table_width_unit: :ch]` writes each column's source width in `ch`
  instead.

  Spec: https://comrak.ee/extensions/grid-table.html
  """

  @type t :: %__MODULE__{
          nodes: [MDExNative.Comrak.ast_node()],
          columns: [MDExNative.Comrak.GridTableColumn.t()]
        }
  defstruct nodes: [], columns: [], sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.GridTableColumn do
  @moduledoc deprecated: "Use MDEx.GridTableColumn instead."
  @moduledoc """
  A column of a grid table: its alignment, and its `width` in display columns
  between the borders, wide characters counting as two.

  See `MDExNative.Comrak.GridTable`
  """

  @type t :: %__MODULE__{
          alignment: :none | :left | :center | :right,
          width: non_neg_integer()
        }
  defstruct alignment: :none, width: 0
end

defmodule MDExNative.Comrak.GridTableRow do
  @moduledoc deprecated: "Use MDEx.GridTableRow instead."
  @moduledoc """
  A row of a grid table, in its head, body, or foot `section`.

  See `MDExNative.Comrak.GridTable`
  """

  @type t :: %__MODULE__{nodes: [MDExNative.Comrak.ast_node()], section: :head | :body | :foot}
  defstruct nodes: [], section: :body, sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.GridTableCell do
  @moduledoc deprecated: "Use MDEx.GridTableCell instead."
  @moduledoc """
  A cell of a grid table row. Unlike `MDExNative.Comrak.TableCell`, it holds
  blocks, and it can span columns and rows. `column` is its zero-based starting
  column.

  See `MDExNative.Comrak.GridTable`
  """

  @type t :: %__MODULE__{
          nodes: [MDExNative.Comrak.ast_node()],
          column: non_neg_integer(),
          colspan: pos_integer(),
          rowspan: pos_integer()
        }
  defstruct nodes: [],
            column: 0,
            colspan: 1,
            rowspan: 1,
            sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.Text do
  @moduledoc deprecated: "Use MDEx.Text instead."
  @moduledoc """
  Literal text.

  Spec: https://github.github.com/gfm/#textual-content
  """

  @type t :: %__MODULE__{literal: String.t()}
  defstruct literal: "", sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.TaskItem do
  @moduledoc deprecated: "Use MDEx.TaskItem instead."
  @moduledoc """
  A task item inside a list.

  Spec: https://github.github.com/gfm/#task-list-items-extension-
  """

  @type t :: %__MODULE__{
          nodes: [MDExNative.Comrak.ast_node()],
          checked: boolean(),
          marker: String.t()
        }
  defstruct nodes: [], checked: false, marker: "", sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.SoftBreak do
  @moduledoc deprecated: "Use MDEx.SoftBreak instead."
  @moduledoc """
  A soft line break.

  Spec: https://github.github.com/gfm/#soft-line-breaks
  """

  @type t :: %__MODULE__{}
  defstruct sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.LineBreak do
  @moduledoc deprecated: "Use MDEx.LineBreak instead."
  @moduledoc """
  A hard line break.

  Spec: https://github.github.com/gfm/#hard-line-breaks
  """

  @type t :: %__MODULE__{}
  defstruct sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.Code do
  @moduledoc deprecated: "Use MDEx.Code instead."
  @moduledoc """
  Inline code span.

  Spec: https://github.github.com/gfm/#code-spans
  """

  @type t :: %__MODULE__{
          num_backticks: non_neg_integer(),
          literal: String.t(),
          attrs: MDExNative.Comrak.Attributes.t() | nil
        }
  defstruct num_backticks: 0,
            literal: "",
            attrs: nil,
            sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.HtmlInline do
  @moduledoc deprecated: "Use MDEx.HtmlInline instead."
  @moduledoc """
  Raw HTML.

  Spec: https://github.github.com/gfm/#raw-html
  """

  @type t :: %__MODULE__{literal: String.t()}
  defstruct literal: "", sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.Raw do
  @moduledoc deprecated: "Use MDEx.Raw instead."
  @moduledoc """
  A Raw output node. This will be inserted verbatim into CommonMark and HTML output. It can only be created programmatically, and is never parsed from input.
  """

  @type t :: %__MODULE__{literal: String.t()}
  defstruct literal: "", sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.Emph do
  @moduledoc deprecated: "Use MDEx.Emph instead."
  @moduledoc """
  Emphasis.

  Spec: https://github.github.com/gfm/#emphasis-and-strong-emphasis
  """

  @type t :: %__MODULE__{nodes: [MDExNative.Comrak.ast_node()]}
  defstruct nodes: [], sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.Strong do
  @moduledoc deprecated: "Use MDEx.Strong instead."
  @moduledoc """
  Strong emphasis.

  Spec: https://github.github.com/gfm/#emphasis-and-strong-emphasis
  """

  @type t :: %__MODULE__{nodes: [MDExNative.Comrak.ast_node()]}
  defstruct nodes: [], sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.Strikethrough do
  @moduledoc deprecated: "Use MDEx.Strikethrough instead."
  @moduledoc """
  Strikethrough.

  Spec: https://github.github.com/gfm/#strikethrough-extension-
  """

  @type t :: %__MODULE__{nodes: [MDExNative.Comrak.ast_node()]}
  defstruct nodes: [], sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.Highlight do
  @moduledoc deprecated: "Use MDEx.Highlight instead."
  @moduledoc """
  Highlight (mark) text.

  Uses double equals syntax: `==highlighted text==`
  """

  @type t :: %__MODULE__{nodes: [MDExNative.Comrak.ast_node()]}
  defstruct nodes: [], sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.Insert do
  @moduledoc deprecated: "Use MDEx.Insert instead."
  @moduledoc """
  Inserted text.

  Uses double plus syntax: `++inserted text++`
  """

  @type t :: %__MODULE__{nodes: [MDExNative.Comrak.ast_node()]}
  defstruct nodes: [], sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.Superscript do
  @moduledoc deprecated: "Use MDEx.Superscript instead."
  @moduledoc """
  Superscript.
  """

  @type t :: %__MODULE__{nodes: [MDExNative.Comrak.ast_node()]}
  defstruct nodes: [], sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.Link do
  @moduledoc deprecated: "Use MDEx.Link instead."
  @moduledoc """
  Link to a URL.

  Spec: https://github.github.com/gfm/#links
  """

  @type t :: %__MODULE__{
          nodes: [MDExNative.Comrak.ast_node()],
          url: String.t(),
          title: String.t() | nil,
          attrs: MDExNative.Comrak.Attributes.t() | nil
        }
  defstruct nodes: [],
            url: "",
            title: nil,
            attrs: nil,
            sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.Image do
  @moduledoc deprecated: "Use MDEx.Image instead."
  @moduledoc """
  An image.

  Spec: https://github.github.com/gfm/#images
  """

  @type t :: %__MODULE__{
          nodes: [MDExNative.Comrak.ast_node()],
          url: String.t(),
          title: String.t() | nil,
          attrs: MDExNative.Comrak.Attributes.t() | nil
        }
  defstruct nodes: [],
            url: "",
            title: nil,
            attrs: nil,
            sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.ShortCode do
  @moduledoc deprecated: "Use MDEx.ShortCode instead."
  @moduledoc """
  Emoji generated from a shortcode.
  """

  @type t :: %__MODULE__{code: String.t(), emoji: String.t()}
  defstruct code: "", emoji: "", sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.Math do
  @moduledoc deprecated: "Use MDEx.Math instead."
  @moduledoc """
  Inline math span.
  """

  @type t :: %__MODULE__{
          dollar_math: boolean(),
          display_math: boolean(),
          latex: boolean(),
          literal: String.t()
        }
  defstruct dollar_math: false,
            display_math: false,
            latex: false,
            literal: "",
            sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.MathBlock do
  @moduledoc deprecated: "Use MDEx.MathBlock instead."
  @moduledoc """
  Display math between lines of only `$$`, enabled with
  `extension: [math_dollars: true, math_dollars_block: true]`.

  The literal is not parsed as Markdown. `closed` records whether a closing
  `$$` line was present; an unclosed block runs to the end of its container.

  Spec: https://comrak.ee/extensions/math-dollars-block.html
  """

  @type t :: %__MODULE__{
          fence_offset: non_neg_integer(),
          literal: String.t(),
          closed: boolean(),
          latex: boolean()
        }
  defstruct fence_offset: 0,
            literal: "",
            closed: true,
            latex: false,
            sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.MultilineBlockQuote do
  @moduledoc deprecated: "Use MDEx.MultilineBlockQuote instead."
  @moduledoc """
  A multiline block quote.

  Spec: https://github.github.com/gfm/#block-quotes
  """

  @type t :: %__MODULE__{
          nodes: [MDExNative.Comrak.ast_node()],
          fence_length: non_neg_integer(),
          fence_offset: non_neg_integer()
        }
  defstruct nodes: [], fence_length: 0, fence_offset: 0, sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.Escaped do
  @moduledoc deprecated: "Use MDEx.Escaped instead."
  @moduledoc """
  An escaped character.

  Spec: https://github.github.com/gfm/#backslash-escapes
  """

  @type t :: %__MODULE__{nodes: [MDExNative.Comrak.ast_node()]}
  defstruct nodes: [], sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.WikiLink do
  @moduledoc deprecated: "Use MDEx.WikiLink instead."
  @moduledoc """
  A wiki link (`[[url]]`) or embed (`![[url]]`).

  `embed` distinguishes embeds in the AST and CommonMark/XML output. HTML
  renders both as links, without fetching or embedding the target content.
  """

  @type t :: %__MODULE__{
          nodes: [MDExNative.Comrak.ast_node()],
          url: String.t(),
          embed: boolean()
        }
  defstruct nodes: [], url: "", embed: false, sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.Underline do
  @moduledoc deprecated: "Use MDEx.Underline instead."
  @moduledoc """
  Underline.
  """

  @type t :: %__MODULE__{nodes: [MDExNative.Comrak.ast_node()]}
  defstruct nodes: [], sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.Subscript do
  @moduledoc deprecated: "Use MDEx.Subscript instead."
  @moduledoc """
  Subscript.
  """

  @type t :: %__MODULE__{nodes: [MDExNative.Comrak.ast_node()]}
  defstruct nodes: [], sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.SpoileredText do
  @moduledoc deprecated: "Use MDEx.SpoileredText instead."
  @moduledoc """
  Spoilered text.
  """

  @type t :: %__MODULE__{nodes: [MDExNative.Comrak.ast_node()]}
  defstruct nodes: [], sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.Subtext do
  @moduledoc deprecated: "Use MDEx.Subtext instead."
  @moduledoc """
  Discord-style subtext.

  Uses curly braces with hyphens syntax: `{-text-}`
  """

  @type t :: %__MODULE__{nodes: [MDExNative.Comrak.ast_node()]}
  defstruct nodes: [], sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.EscapedTag do
  @moduledoc deprecated: "Use MDEx.EscapedTag instead."
  @moduledoc """
  Escaped tag.
  """

  @type t :: %__MODULE__{nodes: [MDExNative.Comrak.ast_node()], literal: String.t()}
  defstruct nodes: [], literal: "", sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.Alert do
  @moduledoc deprecated: "Use MDEx.Alert instead."
  @moduledoc """
  GitHub and GitLab style alerts / admonitions.

  See [GitHub](https://docs.github.com/en/get-started/writing-on-github/getting-started-with-writing-and-formatting-on-github/basic-writing-and-formatting-syntax#alerts)
  and [GitLab](https://docs.gitlab.com/user/markdown/#alerts) docs.
  """

  @type t :: %__MODULE__{
          nodes: [MDExNative.Comrak.ast_node()],
          alert_type: :note | :tip | :important | :warning | :caution,
          title: String.t() | nil,
          multiline: boolean(),
          fence_length: non_neg_integer(),
          fence_offset: non_neg_integer()
        }
  defstruct nodes: [],
            alert_type: :note,
            title: nil,
            multiline: false,
            fence_length: 0,
            fence_offset: 0,
            sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.BlockId do
  @moduledoc deprecated: "Use MDEx.BlockId instead."
  @moduledoc """
  An Obsidian block identifier, `^name` at the end of a block, enabled with
  `extension: [ofm_block_ids: true]`.

  It is the last inline of the block it labels. HTML does not render it as
  text; the block gets `id="^name"` instead. `name` excludes the caret.

  Spec: https://comrak.ee/extensions/ofm-block-ids.html
  """

  @type t :: %__MODULE__{name: String.t()}
  defstruct name: "", sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.LinkReferenceDefinition do
  @moduledoc deprecated: "Use MDEx.LinkReferenceDefinition instead."
  @moduledoc """
  A link reference definition such as `[label]: https://example.com "Title"`,
  kept in the AST with `parse: [leave_link_reference_definitions: true]`.

  Without that option the definition is consumed while parsing and does not
  appear in the AST. It can sit in any container that holds blocks, such as a
  block quote or a list item.

  `label` is the text between the brackets as written, with its whitespace
  trimmed and collapsed. It keeps its case and backslash escapes, so
  `[a\\]b]: /u` has the label `a\\]b`. `url` and `title` are unescaped.

  HTML renders nothing for it. CommonMark writes it back as
  `[label]: url "title"`, and XML as a `link_reference_definition` element.

  Links that use the definition are resolved while parsing: each
  `MDExNative.Comrak.Link` gets its own `url` and `title`. Changing a
  definition later does not change those links, and CommonMark writes them
  inline, such as `[text](url "title")`, not as `[text]`.
  """

  @type t :: %__MODULE__{
          label: String.t(),
          url: String.t(),
          title: String.t(),
          sourcepos: MDExNative.Comrak.Sourcepos.t()
        }
  defstruct label: "", url: "", title: "", sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.CommentInline do
  @moduledoc deprecated: "Use MDEx.CommentInline instead."
  @moduledoc """
  An Obsidian `%%comment%%` span, enabled with `extension: [ofm_comments: true]`.

  The literal excludes the delimiters. Comments are omitted from HTML but
  preserved in the AST, CommonMark, and XML; they are not a way to store secrets.
  """

  @type t :: %__MODULE__{literal: String.t()}
  defstruct literal: "", sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.MultilineComment do
  @moduledoc deprecated: "Use MDEx.MultilineComment instead."
  @moduledoc """
  An Obsidian block comment, enabled with `extension: [ofm_comments: true]`.

  The literal excludes the `%%` delimiters. `closed` records whether a closing
  delimiter was present. HTML omits the comment; CommonMark and XML preserve it.
  """

  @type t :: %__MODULE__{literal: String.t(), closed: boolean()}
  defstruct literal: "", closed: false, sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.Callout do
  @moduledoc deprecated: "Use MDEx.Callout instead."
  @moduledoc """
  An Obsidian callout, enabled with `extension: [ofm_callouts: true]`.

  `callout_type` is normalized (for example, `My Type` becomes `my-type`).
  `metadata` preserves text after `|` in the marker. `fold` is `:none`,
  `:expanded` (`+`), or `:collapsed` (`-`). A custom Markdown title is the
  first child, a `MDExNative.Comrak.CalloutTitle`; remaining children are the body.

  HTML uses `callout`, `callout-title`, and `callout-content` classes and
  `data-callout`, `data-callout-metadata`, and `data-callout-fold` attributes.
  Folding requires the consuming application's CSS/JavaScript.
  """

  @type t :: %__MODULE__{
          nodes: [MDExNative.Comrak.ast_node()],
          callout_type: String.t(),
          metadata: String.t() | nil,
          fold: :none | :expanded | :collapsed
        }
  defstruct nodes: [],
            callout_type: "note",
            metadata: nil,
            fold: :none,
            sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.CalloutTitle do
  @moduledoc deprecated: "Use MDEx.CalloutTitle instead."
  @moduledoc """
  The custom title of an Obsidian callout, as Markdown block children.

  This node must be the first child of a `MDExNative.Comrak.Callout`.
  """

  @type t :: %__MODULE__{nodes: [MDExNative.Comrak.ast_node()]}
  defstruct nodes: [], sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.BlockDirective do
  @moduledoc deprecated: "Use MDEx.BlockDirective instead."
  @moduledoc """
  Container block directive.

  Uses `:::` syntax to create container blocks:

      :::warning
      A paragraph.

      - item one
      - item two
      :::

  Renders as `<div class="warning">...</div>`.
  """

  @type t :: %__MODULE__{
          nodes: [MDExNative.Comrak.ast_node()],
          info: String.t(),
          fence_length: non_neg_integer(),
          fence_offset: non_neg_integer()
        }
  defstruct nodes: [],
            info: "",
            fence_length: 0,
            fence_offset: 0,
            sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.HeexBlock do
  @moduledoc deprecated: "Use MDEx.HeexBlock instead."
  @moduledoc """
  Phoenix LiveView HEEx block-level element.

  Used for HEEx components, directives, comments, and expressions in Markdown.
  """

  @type t :: %__MODULE__{
          nodes: [MDExNative.Comrak.ast_node()],
          literal: String.t(),
          node: String.t()
        }
  defstruct nodes: [], literal: "", node: "", sourcepos: %MDExNative.Comrak.Sourcepos{}
end

defmodule MDExNative.Comrak.HeexInline do
  @moduledoc deprecated: "Use MDEx.HeexInline instead."
  @moduledoc """
  Phoenix LiveView HEEx inline element.

  Used for inline HEEx expressions in Markdown.
  """

  @type t :: %__MODULE__{literal: String.t()}
  defstruct literal: "", sourcepos: %MDExNative.Comrak.Sourcepos{}
end
