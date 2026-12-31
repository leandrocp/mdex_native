//! Writes the HTML that Elixir highlighted with makeup before the render.
//!
//! A NIF can't call Elixir halfway through, so `MDExNative.Render` asks for the
//! code first, with [`code_spans`], highlights each occurrence, and passes the
//! HTML back keyed by language and code. Code without an entry, because no
//! lexer took it, renders as it does without a highlighter.

use std::borrow::Cow;
use std::collections::{BTreeMap, HashMap, VecDeque};
use std::fmt::{self, Write};
use std::sync::{Mutex, MutexGuard, PoisonError};

use comrak::adapters::{SyntaxHighlightMeta, SyntaxHighlighterAdapter};
use comrak::html;
use comrak::nodes::{Node, NodeValue};

use crate::html_formatter::{inline_code_language, InlineCodeHighlighter};

#[derive(Debug, Default)]
pub struct MakeupAdapter {
    /// The attributes of a highlighted `<pre>`, or of a highlighted inline
    /// `<code>`, such as `class="highlight"`.
    pub attributes: Vec<(String, String)>,
    /// The HTML inside `<code>` of each occurrence of a language and code, in
    /// document order.
    pub highlighted: Mutex<HashMap<(String, String), VecDeque<String>>>,
}

/// The language and code of every code block, and of every inline code that
/// names its language when `inline_code` is on.
pub fn code_spans(root: Node<'_>, inline_code: bool) -> Vec<(String, String)> {
    root.descendants()
        .filter_map(|node| {
            let ast = node.data();
            match &ast.value {
                NodeValue::CodeBlock(block) => {
                    let lang = block.info.split([' ', '\t', '\n', '\r']).next()?;
                    Some((lang.to_string(), block.literal.clone()))
                }
                NodeValue::Code(code) if inline_code => {
                    inline_code_language(&code.literal, ast.attrs.as_deref())
                        .map(|(source, lang)| (lang.to_string(), source.to_string()))
                }
                _ => None,
            }
        })
        .collect()
}

/// The adapter's value of an attribute, then the one the author wrote.
fn merge(value: &str, authored: &str) -> String {
    format!("{value} {authored}")
}

impl MakeupAdapter {
    fn highlighted(&self) -> MutexGuard<'_, HashMap<(String, String), VecDeque<String>>> {
        self.highlighted
            .lock()
            .unwrap_or_else(PoisonError::into_inner)
    }

    fn has_html(&self, lang: &str, code: &str) -> bool {
        self.highlighted()
            .get(&(lang.to_string(), code.to_string()))
            .is_some_and(|htmls| !htmls.is_empty())
    }

    fn next_html(&self, lang: &str, code: &str) -> Option<String> {
        self.highlighted()
            .get_mut(&(lang.to_string(), code.to_string()))?
            .pop_front()
    }
}

impl SyntaxHighlighterAdapter for MakeupAdapter {
    fn write_pre_tag(
        &self,
        output: &mut dyn Write,
        highlight: &SyntaxHighlightMeta<'_>,
        attributes: BTreeMap<&str, Cow<'_, str>>,
    ) -> fmt::Result {
        let mut attributes: BTreeMap<&str, Cow<'_, str>> = attributes;
        if self.has_html(highlight.lang, highlight.code) {
            for (name, value) in &self.attributes {
                attributes
                    .entry(name)
                    .and_modify(|authored| *authored = merge(value, authored).into())
                    .or_insert_with(|| value.into());
            }
        }
        html::write_opening_tag(output, "pre", attributes)
    }

    fn write_code_tag(
        &self,
        output: &mut dyn Write,
        _highlight: &SyntaxHighlightMeta<'_>,
        attributes: BTreeMap<&str, Cow<'_, str>>,
    ) -> fmt::Result {
        html::write_opening_tag(output, "code", attributes)
    }

    fn write_highlighted(
        &self,
        output: &mut dyn Write,
        highlight: &SyntaxHighlightMeta<'_>,
    ) -> fmt::Result {
        match self.next_html(highlight.lang, highlight.code) {
            Some(html) => output.write_str(&html),
            None => html::escape(output, highlight.code),
        }
    }
}

impl InlineCodeHighlighter for MakeupAdapter {
    fn write_inline_code(
        &self,
        output: &mut dyn Write,
        source: &str,
        language: &str,
        attrs: &[(String, String)],
    ) -> fmt::Result {
        let mut attrs = attrs.to_vec();
        match self.next_html(language, source) {
            Some(html) => {
                for (name, value) in self.attributes.iter().rev() {
                    match attrs.iter_mut().find(|(key, _)| key == name) {
                        Some((_, authored)) => *authored = merge(value, authored),
                        None => attrs.insert(0, (name.clone(), value.clone())),
                    }
                }
                html::write_opening_tag(output, "code", attrs)?;
                output.write_str(&html)?;
            }
            None => {
                html::write_opening_tag(output, "code", attrs)?;
                html::escape(output, source)?;
            }
        }
        output.write_str("</code>")
    }
}

#[cfg(test)]
mod tests {
    use std::sync::Arc;

    use comrak::options::Plugins;
    use comrak::{parse_document, Arena, Options};
    use pretty_assertions::assert_eq;

    use super::*;
    use crate::html_formatter::{Highlighters, MdexFormatter};

    fn options() -> Options<'static> {
        let mut options = Options::default();
        options.extension.fenced_code_attributes = true;
        options.extension.inline_code_attributes = true;
        options.render.r#unsafe = true;
        options.render.attributes = true;
        options
    }

    fn render(markdown: &str, highlighted: &[(&str, &str, &str)]) -> String {
        let adapter = Arc::new(MakeupAdapter {
            attributes: vec![("class".into(), "highlight".into())],
            highlighted: Mutex::new(highlighted.iter().fold(
                HashMap::new(),
                |mut map: HashMap<_, VecDeque<_>>, (lang, code, html)| {
                    map.entry((lang.to_string(), code.to_string()))
                        .or_default()
                        .push_back(html.to_string());
                    map
                },
            )),
        });
        let mut plugins = Plugins::default();
        plugins.render.codefence_syntax_highlighter = Some(adapter.as_ref());
        let arena = Arena::new();
        let options = options();
        let root = parse_document(&arena, markdown, &options);
        let mut output = String::new();
        MdexFormatter::format_document_with_plugins(
            root,
            &options,
            &mut output,
            &plugins,
            Highlighters {
                inline_code: Some(adapter.clone()),
                code_block: None,
            },
        )
        .unwrap();
        output
    }

    #[test]
    fn collects_every_fence_and_labelled_inline_code() {
        let arena = Arena::new();
        let options = options();
        let markdown = "> ```a b=c\n> 1\n> ```\n\n`2{:b}` `3` `4`{.language-c}\n\n```\n5\n```\n";
        let root = parse_document(&arena, markdown, &options);
        let pair = |lang: &str, code: &str| (lang.to_string(), code.to_string());

        assert_eq!(
            code_spans(root, true),
            [
                pair("a", "1\n"),
                pair("b", "2"),
                pair("c", "4"),
                pair("", "5\n")
            ]
        );
        assert_eq!(code_spans(root, false), [pair("a", "1\n"), pair("", "5\n")]);
    }

    #[test]
    fn writes_the_html_of_the_language_and_code() {
        assert_eq!(
            render(
                "```a\n1\n```\n\n`1{:a}`\n",
                &[("a", "1\n", "<i>1</i>"), ("a", "1", "<b>1</b>")]
            ),
            "<pre class=\"highlight\"><code class=\"language-a\"><i>1</i></code></pre>\n\
             <p><code class=\"highlight\"><b>1</b></code></p>\n"
        );
    }

    #[test]
    fn writes_each_occurrence_its_own_html() {
        assert_eq!(
            render(
                "```a\n1\n```\n\n`1{:a}` `1{:a}`\n\n```a\n1\n```\n",
                &[
                    ("a", "1\n", "<i>1</i>"),
                    ("a", "1", "<b>1</b>"),
                    ("a", "1", "<b>2</b>"),
                    ("a", "1\n", "<i>2</i>")
                ]
            ),
            "<pre class=\"highlight\"><code class=\"language-a\"><i>1</i></code></pre>\n\
             <p><code class=\"highlight\"><b>1</b></code> <code class=\"highlight\"><b>2</b></code></p>\n\
             <pre class=\"highlight\"><code class=\"language-a\"><i>2</i></code></pre>\n"
        );
    }

    #[test]
    fn writes_code_without_an_entry_as_plain_code() {
        assert_eq!(
            render(
                "```b {.x}\n<\n```\n\n`<{:b}`{.x}\n",
                &[("a", "<\n", "<i>1</i>"), ("a", "<", "<b>1</b>")]
            ),
            "<pre class=\"x\"><code class=\"language-b\">&lt;\n</code></pre>\n\
             <p><code class=\"x\">&lt;</code></p>\n"
        );
    }

    #[test]
    fn writes_authored_classes_after_its_own() {
        assert_eq!(
            render(
                "```a {#i .x style=\"top: 0\"}\n1\n```\n\n`1{:a}`{#i .x style=\"top: 0\"}\n",
                &[("a", "1\n", "1"), ("a", "1", "1")]
            ),
            "<pre class=\"highlight x\" id=\"i\" style=\"top: 0\"><code class=\"language-a\">1</code></pre>\n\
             <p><code id=\"i\" class=\"highlight x\" style=\"top: 0\">1</code></p>\n"
        );
    }
}
