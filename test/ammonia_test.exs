defmodule MDExNative.AmmoniaTest do
  use ExUnit.Case

  doctest MDExNative.Ammonia

  test "sanitizes html with default options" do
    html = ~s|<script>alert("xss")</script><p>Hello <strong>MDEx</strong></p>|

    assert MDExNative.Ammonia.safe_html(html) == "<p>Hello <strong>MDEx</strong></p>"
  end

  test "escapes curly braces in code by default" do
    html = ~s|<p><code>{:ok, :mdex}</code></p>|

    assert MDExNative.Ammonia.safe_html(html) == "<p><code>&lbrace;:ok, :mdex&rbrace;</code></p>"
  end

  test "keeps curly braces in code with escape_curly_braces_in_code: false" do
    html = ~s|<p><code>{:ok, :mdex}</code></p>|

    assert MDExNative.Ammonia.safe_html(html, escape_curly_braces_in_code: false) ==
             "<p><code>{:ok, :mdex}</code></p>"
  end

  test "accepts sanitize keyword options" do
    assert MDExNative.Ammonia.safe_html("<h1>Title</h1><p>Content</p>",
             sanitize: [rm_tags: ["h1"]]
           ) == "Title<p>Content</p>"
  end

  test "accepts normalized sanitize options" do
    sanitize = {:custom, %{tags: %{rm: ["h1"]}}}

    assert MDExNative.Ammonia.safe_html("<h1>Title</h1><p>Content</p>", sanitize: sanitize) ==
             "Title<p>Content</p>"
  end

  test "normalizes the :default sanitize atom to :clean" do
    assert MDExNative.Sanitize.normalize(:default) == :clean
  end

  test "normalizes custom sanitize options to themselves" do
    custom = {:custom, %{tags: %{set: ["p"]}}}

    assert {:custom, %{tags: %{set: ["p"]}}} = MDExNative.Sanitize.normalize(custom)
  end

  test "sanitize: nil leaves html unsanitized" do
    assert MDExNative.Ammonia.safe_html("<script>bad()</script>", sanitize: nil) ==
             "<script>bad()</script>"
  end

  test "sanitize: :clean removes scripts" do
    assert MDExNative.Ammonia.safe_html("<script>bad()</script>", sanitize: :clean) == ""
  end

  test "filters style properties" do
    assert MDExNative.Ammonia.safe_html(
             ~s|<p style="font-weight: heavy; color: red">Content</p>|,
             sanitize: [add_generic_attributes: ["style"], filter_style_properties: ["color"]]
           ) == ~s|<p style="color:red">Content</p>|
  end

  @style_html ~s|<style>p{position:fixed}</style><p style="position: fixed">x</p>|

  for {name, tags} <- [
        {"added with add_tags", [add_tags: ["style"]]},
        {"listed in tags", [tags: ["style", "p"]]}
      ] do
    @tags tags

    test "ignores the style property filter when the style tag is #{name}" do
      html = @style_html

      assert MDExNative.Ammonia.safe_html(html,
               sanitize:
                 @tags ++
                   [
                     rm_clean_content_tags: ["style"],
                     add_generic_attributes: ["style"],
                     filter_style_properties: ["color"]
                   ]
             ) == html
    end
  end

  test "applies the style property filter when the style tag is added and removed again" do
    html = @style_html

    assert MDExNative.Ammonia.safe_html(html,
             sanitize: [
               add_tags: ["style"],
               rm_tags: ["style"],
               add_generic_attributes: ["style"],
               filter_style_properties: ["color"]
             ]
           ) == ~s|<p style="">x</p>|
  end

  test "validates keyword options" do
    assert_raise ArgumentError, ~r/unknown keys \[:unknown\]/, fn ->
      MDExNative.Ammonia.safe_html("<p>ok</p>", unknown: true)
    end
  end
end
