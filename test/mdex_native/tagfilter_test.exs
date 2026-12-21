defmodule MDExNative.TagfilterTest do
  use ExUnit.Case, async: true

  alias MDExNative.Comrak

  @options [extension: [tagfilter: true], render: [unsafe: true]]
  @tags ~w(title textarea style xmp iframe noembed noframes script plaintext)

  for tag <- @tags, name <- [tag, String.upcase(tag)] do
    @name name

    test "deprecated tagfilter filters inline <#{name}>" do
      html = "<#{@name}>content</#{@name}>"
      filtered = "&lt;#{@name}>content&lt;/#{@name}>"

      assert Comrak.markdown_to_html!("before #{html} after", @options) ==
               "<p>before #{filtered} after</p>\n"
    end

    test "deprecated tagfilter filters <#{name}> in an HTML block" do
      html = "<#{@name}>content</#{@name}>"
      filtered = "&lt;#{@name}>content&lt;/#{@name}>"

      assert Comrak.markdown_to_html!("<div>#{html}</div>", @options) ==
               "<div>#{filtered}</div>\n"
    end
  end

  test "filters only whole tag names and preserves allowed HTML" do
    markdown = "<div>é<script src=\"x\"/><scripture>x</scripture><b>ok</b></div>"

    assert Comrak.markdown_to_html!(markdown, @options) ==
             "<div>é&lt;script src=\"x\"/><scripture>x</scripture><b>ok</b></div>\n"
  end

  for {name, extension} <- [{"by default", []}, {"when false", [tagfilter: false]}] do
    @extension extension

    test "remains disabled #{name}" do
      markdown = "<script>alert(1)</script>"

      assert Comrak.markdown_to_html!(markdown, extension: @extension, render: [unsafe: true]) ==
               markdown <> "\n"
    end
  end

  test "safe rendering takes precedence over tagfilter" do
    markdown = "<script>alert(1)</script>"

    assert Comrak.markdown_to_html!(markdown, extension: [tagfilter: true]) ==
             "<!-- raw HTML omitted -->\n"
  end

  test "escape takes precedence over tagfilter" do
    markdown = "<script>alert(1)</script>"

    assert Comrak.markdown_to_html!(markdown,
             extension: [tagfilter: true],
             render: [unsafe: true, escape: true]
           ) == "&lt;script&gt;alert(1)&lt;/script&gt;\n"
  end

  for {name, markdown} <- [
        {"filter inline code", "`<script>`"},
        {"filter a fenced code block", "```html\n<script>x</script>\n```"},
        {"change image alt text", "![<script>x</script>](x)"}
      ] do
    @markdown markdown

    test "does not #{name}" do
      assert Comrak.markdown_to_html!(@markdown, @options) ==
               Comrak.markdown_to_html!(@markdown, render: [unsafe: true])
    end
  end

  test "preserves filtering when rendering an existing document" do
    markdown = "before <script>x</script> after\n\n<div><style>x</style></div>"
    document = Comrak.parse_document!(markdown, @options)

    assert Comrak.document_to_html!(document, @options) ==
             "<p>before &lt;script>x&lt;/script> after</p>\n<div>&lt;style>x&lt;/style></div>\n"
  end

  test "renders raw HTML of a document parsed with tagfilter when rendering without it" do
    markdown = "before <script>x</script> after\n\n<div><style>x</style></div>"
    document = Comrak.parse_document!(markdown, @options)

    assert Comrak.document_to_html!(document, render: [unsafe: true]) =~ "<script>x</script>"
  end

  test "retains custom link and image attributes with tagfilter enabled" do
    options = [extension: [tagfilter: true, link_attributes: true], render: [unsafe: true]]

    assert Comrak.markdown_to_html!("[link](x){.external} ![image](x){width=100}", options) ==
             "<p><a href=\"x\" class=\"external\">link</a> <img src=\"x\" alt=\"image\" width=\"100\" /></p>\n"
  end
end
