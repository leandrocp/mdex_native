//! Rendering a Comrak code fence with Lumis.
//!
//! Comrak owns the closing `</code></pre>`, and its adapter contract predates
//! Lumis's formatters, so the output has to be trimmed to match. Everything
//! else here is MDEx decorator policy: which info-string options override
//! which formatter option, and what an unset one defaults to. Reading the
//! options out of the info string is `lumis_core::code_fence`'s job.

use std::collections::HashMap;
use std::ops::RangeInclusive;

use lumis_core::code_fence::CodeFenceMeta;
use lumis_core::events::HighlightEvent;
use lumis_core::formatter::html::{
    css_variable_names, multi_themes_pre_attrs, open_tag, pre_attrs, AttrValue,
};
use lumis_core::formatter::BudgetExhausted;
use lumis_core::languages::Language;

use crate::types::options::ExBudget;
use lumis_core::elixir::{
    ExAppearance, ExAttrValue, ExFormatterOption, ExHtmlElement, ExHtmlInlineHighlightLines,
    ExHtmlInlineHighlightLinesStyle, ExHtmlLinkedHighlightLines, ExHtmlStructure, ExLineSpec,
    ExTheme, ThemeOrString,
};
use lumis_core::formatter::html_inline::HighlightLinesStyle;

/// A fence as Lumis renders it, up to the `</code></pre>` Comrak writes.
pub struct CodeFence {
    /// The formatter's header open tag, if any, then the `<pre>` and its code.
    pub html: String,
    /// The formatter's header close tag, for whoever writes after Comrak's
    /// `</code></pre>`.
    pub close_tag: Option<String>,
}

// The decorators and the `<pre>` attributes are both what Comrak reported
// about this fence, alongside the adapter's own settings.
#[allow(clippy::too_many_arguments)]
pub fn render_code_fence(
    source: &str,
    language: Option<&str>,
    formatter: Option<ExFormatterOption>,
    rainbow_brackets: bool,
    word_diff: bool,
    budget: ExBudget,
    meta: &CodeFenceMeta,
    pre_attrs: &[(String, String)],
) -> Result<CodeFence, String> {
    // Comrak includes the code-fence terminator's newline in the literal. Its
    // adapter contract historically did not turn that into another visual line.
    let source = source.strip_suffix('\n').unwrap_or(source);
    // A fence without an info string stays plain. Content detection would let a
    // shebang or a doctype inside a bare fence pick a language MDEx never named.
    let language = Language::guess(Some(language.unwrap_or("plaintext")), source);
    let mut formatter = with_mdex_attributes(formatter.unwrap_or_default(), meta);
    extend_pre_attrs(&mut formatter, pre_attrs);
    let close_tag = header_close_tag(&formatter);
    let formatter = formatter.into_formatter(language)?;

    let (events, exhausted) = highlight(source, language, rainbow_brackets, word_diff, budget);

    let mut output = Vec::new();
    formatter
        .render_budgeted_or(source, &events, &mut output, exhausted)
        .map_err(|error| error.to_string())?;
    let output = String::from_utf8(output).map_err(|error| error.to_string())?;

    output
        .strip_suffix(close_tag.as_deref().unwrap_or_default())
        .and_then(|output| output.strip_suffix("</code></pre>"))
        .map(|html| CodeFence {
            html: html.to_owned(),
            close_tag,
        })
        .ok_or_else(|| "Lumis formatter did not produce HTML code-fence output".to_string())
}

fn header_close_tag(formatter: &ExFormatterOption) -> Option<String> {
    use ExFormatterOption as F;

    match formatter {
        F::HtmlInline { header, .. }
        | F::HtmlLinked { header, .. }
        | F::HtmlMultiThemes { header, .. } => {
            header.as_ref().map(|header| header.close_tag.clone())
        }
        _ => None,
    }
}

/// Renders inline code as a whole `<code>` element: the token spans of the
/// formatter's inline structure, inside a tag carrying the `lumis` class and the
/// theme's colors merged with `attrs`, as a block's `<pre>` would carry them.
///
/// The formatter goes through the same mapping as a fence, so a terminal or
/// BBCode formatter renders as inline HTML here too. Its `pre_class` and
/// `pre_attrs` belong to blocks and are left out. A language that does not
/// name a known one renders as plain text; nothing is guessed from content.
pub fn render_inline_code(
    source: &str,
    language: &str,
    formatter: Option<ExFormatterOption>,
    rainbow_brackets: bool,
    word_diff: bool,
    budget: ExBudget,
    attrs: &[(String, String)],
) -> Result<String, String> {
    let language = language.parse().unwrap_or(Language::PlainText);
    let mut formatter =
        with_mdex_attributes(formatter.unwrap_or_default(), &CodeFenceMeta::default());
    let attrs: Vec<(String, AttrValue)> = attrs
        .iter()
        .map(|(name, value)| (name.clone(), AttrValue::Value(value.clone())))
        .collect();

    let code_attrs = match &mut formatter {
        ExFormatterOption::HtmlInline {
            structure,
            theme,
            header,
            ..
        } => {
            *structure = ExHtmlStructure::Inline;
            *header = None;
            let theme = theme.clone().and_then(|theme| match theme {
                ThemeOrString::Theme(theme) => Some(theme.into()),
                ThemeOrString::String(name) => lumis_core::themes::get(&name).ok(),
            });
            pre_attrs(None, theme.as_ref(), &attrs)
        }
        ExFormatterOption::HtmlMultiThemes {
            structure,
            themes,
            default_theme,
            css_variable_prefix,
            header,
            ..
        } => {
            *structure = ExHtmlStructure::Inline;
            *header = None;
            let themes = themes
                .iter()
                .map(|(name, theme)| (name.clone(), theme.clone().into()))
                .collect();
            multi_themes_pre_attrs(
                None,
                &themes,
                default_theme.as_deref(),
                css_variable_prefix
                    .as_deref()
                    .unwrap_or(lumis_core::formatter::HtmlMultiThemes::DEFAULT_CSS_VARIABLE_PREFIX),
                &attrs,
            )
        }
        ExFormatterOption::HtmlLinked {
            structure, header, ..
        } => {
            *structure = ExHtmlStructure::Inline;
            *header = None;
            pre_attrs(None, None, &attrs)
        }
        // `with_mdex_attributes` only returns the HTML formatters.
        _ => pre_attrs(None, None, &attrs),
    };

    let (events, exhausted) = highlight(source, language, rainbow_brackets, word_diff, budget);
    let mut output = Vec::new();
    open_tag(&mut output, "code", &code_attrs).map_err(|error| error.to_string())?;
    formatter
        .into_formatter(language)?
        .render_budgeted_or(source, &events, &mut output, exhausted)
        .map_err(|error| error.to_string())?;
    output.extend_from_slice(b"</code>");

    String::from_utf8(output).map_err(|error| error.to_string())
}

/// Highlight events for `source`, nested the way Lumis renders them.
///
/// Missing parsers, broken queries, and runtime failures cost only this code's
/// highlighting, not the surrounding document: the caller keeps its formatter
/// so it still escapes and styles the plain source.
fn highlight(
    source: &str,
    language: Language,
    rainbow_brackets: bool,
    word_diff: bool,
    budget: ExBudget,
) -> (Vec<HighlightEvent<'static>>, Option<BudgetExhausted>) {
    let plain = || {
        vec![HighlightEvent::Source {
            start: 0,
            end: source.len(),
        }]
    };

    if language == Language::PlainText {
        return (plain(), None);
    }

    let highlighted = crate::lumis_runtime::executor().ok().and_then(|executor| {
        executor
            .highlight(
                source,
                language.id_name(),
                rainbow_brackets,
                word_diff,
                budget,
            )
            .ok()
    });

    match highlighted {
        Some(output) => (output.events, output.budget),
        None => (plain(), None),
    }
}

/// Applies MDEx's info-string decorators over the formatter the caller asked for.
///
/// A decorator wins over the option, an unset option falls back to what MDEx
/// has always rendered, and `header` passes through for the caller to close
/// after Comrak's `</code></pre>`. A code fence is a block, so `structure` is always `:block`: inline output has no `</pre>` for
/// Comrak's closing tags to match.
fn with_mdex_attributes(formatter: ExFormatterOption, meta: &CodeFenceMeta) -> ExFormatterOption {
    use ExFormatterOption as F;

    match formatter {
        F::HtmlInline {
            structure: _,
            theme,
            pre_class,
            pre_attrs,
            code_attrs,
            italic,
            include_highlights,
            highlight_lines,
            line_numbers,
            header,
        } => html_inline_with_attributes(
            InlineFormatter {
                theme,
                pre_class,
                pre_attrs,
                code_attrs,
                italic,
                include_highlights,
                highlight_lines,
                line_numbers,
                header,
            },
            meta,
        ),
        F::HtmlLinked {
            structure: _,
            pre_class,
            pre_attrs,
            code_attrs,
            highlight_lines,
            line_numbers,
            header,
        } => F::HtmlLinked {
            structure: ExHtmlStructure::Block,
            pre_class: meta.pre_class.clone().or(pre_class),
            pre_attrs,
            code_attrs,
            highlight_lines: linked_highlight_lines(meta).or(highlight_lines),
            line_numbers,
            header,
        },
        // A fence that names a theme renders with that one alone.
        F::HtmlMultiThemes {
            pre_class,
            pre_attrs,
            code_attrs,
            italic,
            include_highlights,
            highlight_lines,
            line_numbers,
            header,
            ..
        } if meta.theme.is_some() => html_inline_with_attributes(
            InlineFormatter {
                theme: None,
                pre_class,
                pre_attrs,
                code_attrs,
                italic,
                include_highlights,
                highlight_lines,
                line_numbers,
                header,
            },
            meta,
        ),
        F::HtmlMultiThemes {
            structure: _,
            themes,
            default_theme,
            css_variable_prefix,
            pre_class,
            pre_attrs,
            code_attrs,
            italic,
            include_highlights,
            highlight_lines,
            line_numbers,
            header,
        } => F::HtmlMultiThemes {
            structure: ExHtmlStructure::Block,
            highlight_lines: multi_theme_highlight_lines(
                highlight_lines,
                &themes,
                default_theme.as_deref(),
                css_variable_prefix.as_deref(),
                meta,
            ),
            themes,
            default_theme,
            css_variable_prefix,
            pre_class: meta.pre_class.clone().or(pre_class),
            pre_attrs,
            code_attrs,
            italic,
            include_highlights: meta.include_highlights.unwrap_or(include_highlights),
            line_numbers,
            header,
        },
        // A terminal formatter cannot render into a code fence; MDEx has always
        // treated it as the inline HTML one.
        F::Terminal {
            theme,
            line_numbers,
            ..
        } => html_inline_with_attributes(
            InlineFormatter {
                theme,
                line_numbers,
                ..InlineFormatter::default()
            },
            meta,
        ),
        // BBCode carries its own highlight-line shape, which the inline HTML
        // formatter cannot take. A fence's `highlight_lines` is read from the
        // decorator instead.
        F::BbcodeScoped { .. } => F::HtmlInline {
            structure: ExHtmlStructure::Block,
            theme: None,
            pre_class: meta.pre_class.clone(),
            pre_attrs: Vec::new(),
            code_attrs: Vec::new(),
            italic: false,
            include_highlights: meta.include_highlights.unwrap_or(false),
            highlight_lines: inline_highlight_lines(meta, None),
            line_numbers: false,
            header: None,
        },
    }
}

/// Adds the fence's own attributes after the formatter's `pre_attrs`. Lumis
/// joins a `class` with its own and appends a `style` to the theme's, and any
/// other name replaces an earlier value.
fn extend_pre_attrs(formatter: &mut ExFormatterOption, authored: &[(String, String)]) {
    use ExFormatterOption as F;

    if let F::HtmlInline { pre_attrs, .. }
    | F::HtmlLinked { pre_attrs, .. }
    | F::HtmlMultiThemes { pre_attrs, .. } = formatter
    {
        pre_attrs.extend(
            authored
                .iter()
                .map(|(name, value)| (name.clone(), ExAttrValue::Value(value.clone()))),
        );
    }
}

/// The inline HTML formatter's settings, as they stand before MDEx's
/// info-string decorators are applied over them.
#[derive(Default)]
struct InlineFormatter {
    theme: Option<ThemeOrString>,
    pre_class: Option<String>,
    pre_attrs: Vec<(String, ExAttrValue)>,
    code_attrs: Vec<(String, ExAttrValue)>,
    italic: bool,
    include_highlights: bool,
    highlight_lines: Option<ExHtmlInlineHighlightLines>,
    line_numbers: bool,
    header: Option<ExHtmlElement>,
}

fn html_inline_with_attributes(
    formatter: InlineFormatter,
    meta: &CodeFenceMeta,
) -> ExFormatterOption {
    let theme = meta
        .theme
        .as_ref()
        .map(|name| ThemeOrString::String(name.to_lowercase().replace(' ', "")))
        .or(formatter.theme)
        .or_else(|| Some(ThemeOrString::String("onedark".to_string())));

    ExFormatterOption::HtmlInline {
        structure: ExHtmlStructure::Block,
        pre_class: meta.pre_class.clone().or(formatter.pre_class),
        pre_attrs: formatter.pre_attrs,
        code_attrs: formatter.code_attrs,
        italic: formatter.italic,
        include_highlights: meta
            .include_highlights
            .unwrap_or(formatter.include_highlights),
        highlight_lines: inline_highlight_lines(meta, Some(line_background(&theme)))
            .or(formatter.highlight_lines),
        line_numbers: formatter.line_numbers,
        theme,
        header: formatter.header,
    }
}

/// A multi-theme block resolves `style: :theme` against the decorator's theme,
/// which the formatter itself cannot see, or else against every theme.
fn multi_theme_highlight_lines(
    highlight_lines: Option<ExHtmlInlineHighlightLines>,
    themes: &HashMap<String, ExTheme>,
    default_theme: Option<&str>,
    css_variable_prefix: Option<&str>,
    meta: &CodeFenceMeta,
) -> Option<ExHtmlInlineHighlightLines> {
    let background = match &meta.theme {
        Some(name) => line_background(&Some(ThemeOrString::String(name.clone()))),
        None => multi_theme_line_background(themes, default_theme, css_variable_prefix),
    };

    let mut lines = inline_highlight_lines(meta, Some(background.clone())).or(highlight_lines)?;

    // `:theme` resolves against the one theme a formatter renders with, and a
    // multi-theme block has no such theme. Both the decorator's own
    // `highlight_lines_style="theme"` and an inherited one land here.
    if matches!(lines.style, Some(ExHtmlInlineHighlightLinesStyle::Theme)) {
        lines.style = Some(ExHtmlInlineHighlightLinesStyle::Style { style: background });
    }

    Some(lines)
}

/// Values go through verbatim. `lumis-core` escapes every attribute it writes,
/// so escaping here too would render a quote as `&amp;quot;`.
fn inline_highlight_lines(
    meta: &CodeFenceMeta,
    default_style: Option<String>,
) -> Option<ExHtmlInlineHighlightLines> {
    let style = match &meta.highlight_lines_style {
        Some(HighlightLinesStyle::Theme) => Some(ExHtmlInlineHighlightLinesStyle::Theme),
        Some(HighlightLinesStyle::Style(style)) => Some(ExHtmlInlineHighlightLinesStyle::Style {
            style: style.clone(),
        }),
        None => default_style.map(|style| ExHtmlInlineHighlightLinesStyle::Style { style }),
    };

    Some(ExHtmlInlineHighlightLines {
        lines: line_specs(meta.highlight_lines.as_deref()?),
        style,
        class: meta.highlight_lines_class.clone(),
    })
}

fn line_background(theme: &Option<ThemeOrString>) -> String {
    let is_light = match theme {
        Some(ThemeOrString::Theme(theme)) => theme.appearance == ExAppearance::Light,
        Some(ThemeOrString::String(name)) => lumis_core::themes::get(name)
            .map(|theme| theme.appearance == lumis_core::themes::Appearance::Light)
            .unwrap_or_else(|_| name.to_lowercase().contains("light")),
        None => false,
    };

    format!("background-color: {};", line_color(is_light))
}

/// The default theme's background is inline and every other theme's is the
/// `-bg` variable Lumis gives that theme, so the page's rule for
/// `.lumis span` picks the line's color together with the code's.
fn multi_theme_line_background(
    themes: &HashMap<String, ExTheme>,
    default_theme: Option<&str>,
    css_variable_prefix: Option<&str>,
) -> String {
    let (light, dark) = (line_color(true), line_color(false));

    if default_theme == Some("light-dark()") {
        return format!(
            "background-color: {light}; background-color: light-dark({light}, {dark});"
        );
    }

    let prefix = css_variable_prefix
        .unwrap_or(lumis_core::formatter::HtmlMultiThemes::DEFAULT_CSS_VARIABLE_PREFIX);
    let mut themes: Vec<_> = themes.iter().collect();
    themes.sort_by_key(|(name, _)| (Some(name.as_str()) != default_theme, *name));

    themes
        .into_iter()
        .map(|(name, theme)| {
            let color = line_color(theme.appearance == ExAppearance::Light);
            if Some(name.as_str()) == default_theme {
                format!("background-color: {color};")
            } else {
                format!("{}:{color};", css_variable_names(prefix, name)[1])
            }
        })
        .collect::<Vec<_>>()
        .join(" ")
}

fn line_color(is_light: bool) -> &'static str {
    if is_light {
        "#e7eaf0"
    } else {
        "#3b4252"
    }
}

fn linked_highlight_lines(meta: &CodeFenceMeta) -> Option<ExHtmlLinkedHighlightLines> {
    Some(ExHtmlLinkedHighlightLines {
        lines: line_specs(meta.highlight_lines.as_deref()?),
        class: meta
            .highlight_lines_class
            .clone()
            .unwrap_or_else(|| "highlighted".to_string()),
    })
}

fn line_specs(ranges: &[RangeInclusive<usize>]) -> Vec<ExLineSpec> {
    ranges
        .iter()
        .map(|range| match (*range.start(), *range.end()) {
            (start, end) if start == end => ExLineSpec::Single(start),
            (start, end) => ExLineSpec::Range {
                start,
                end,
                step: 1,
            },
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn render(
        source: &str,
        language: Option<&str>,
        formatter: Option<ExFormatterOption>,
        attributes: &[(&str, &str)],
    ) -> String {
        let rainbow_brackets = false;
        let attributes = meta(attributes);

        render_code_fence(
            source,
            language,
            formatter,
            rainbow_brackets,
            false,
            ExBudget::default(),
            &attributes,
            &[],
        )
        .unwrap()
        .html
    }

    fn header() -> Option<ExHtmlElement> {
        Some(ExHtmlElement {
            open_tag: "<div class=\"snippet\"><button>Copy</button>".to_string(),
            close_tag: "</div>".to_string(),
        })
    }

    /// The meta a fence carrying these options would have, each value in
    /// single quotes so it can hold spaces and double quotes.
    fn meta(attributes: &[(&str, &str)]) -> CodeFenceMeta {
        let meta = attributes
            .iter()
            .map(|(key, value)| format!("{key}='{value}'"))
            .collect::<Vec<_>>()
            .join(" ");
        lumis_core::code_fence::parse_meta(&meta)
    }

    fn inline_formatter(
        include_highlights: bool,
        highlight_lines: Option<ExHtmlInlineHighlightLines>,
    ) -> ExFormatterOption {
        ExFormatterOption::HtmlInline {
            structure: ExHtmlStructure::Block,
            theme: Some(ThemeOrString::String("onedark".to_string())),
            pre_class: None,
            pre_attrs: Vec::new(),
            code_attrs: Vec::new(),
            italic: false,
            include_highlights,
            highlight_lines,
            line_numbers: false,
            header: None,
        }
    }

    #[test]
    fn a_malformed_line_part_drops_only_itself() {
        let html = render(
            "one\ntwo\nthree\n",
            Some("plaintext"),
            None,
            &[("highlight_lines", "1, oops, 3")],
        );

        assert_eq!(
            html.matches("background-color: #3b4252;").count(),
            2,
            "{html}"
        );
    }

    #[test]
    fn a_line_spec_with_no_valid_part_keeps_the_formatter_lines() {
        let formatter_lines = ExHtmlInlineHighlightLines {
            lines: vec![ExLineSpec::Single(2)],
            style: Some(ExHtmlInlineHighlightLinesStyle::Style {
                style: "color: red;".to_string(),
            }),
            class: None,
        };
        let html = render(
            "one\ntwo\n",
            Some("plaintext"),
            Some(inline_formatter(false, Some(formatter_lines))),
            &[("highlight_lines", "oops")],
        );

        assert_eq!(html.matches("color: red;").count(), 1, "{html}");
    }

    #[test]
    fn include_highlights_overrides_the_formatter_either_way() {
        let include_highlights = |formatter_value, decorator| {
            let formatter = with_mdex_attributes(
                inline_formatter(formatter_value, None),
                &meta(&[("include_highlights", decorator)]),
            );
            matches!(
                formatter,
                ExFormatterOption::HtmlInline {
                    include_highlights: true,
                    ..
                }
            )
        };

        assert!(include_highlights(false, "true"));
        assert!(!include_highlights(true, "false"));
        // An unreadable value leaves the formatter's own setting alone.
        assert!(include_highlights(true, "yes"));
        assert!(!include_highlights(false, "yes"));
    }

    #[test]
    fn omits_the_closing_tags_comrak_writes_itself() {
        let html = render("hello\n", Some("plaintext"), None, &[]);
        assert!(html.starts_with("<pre"), "{html}");
        assert!(!html.contains("</code></pre>"), "{html}");
    }

    #[test]
    fn does_not_render_the_code_fence_terminator_as_a_line() {
        let one_line = render("hello\n", Some("plaintext"), None, &[]);
        assert_eq!(one_line.matches("data-line=").count(), 1, "{one_line}");
    }

    #[test]
    fn a_fence_without_an_info_string_stays_plain() {
        let html = render("#!/usr/bin/env python\nx = 1\n", None, None, &[]);
        assert!(html.contains("language-plaintext"), "{html}");
        assert!(!html.contains("language-python"), "{html}");
    }

    #[test]
    fn decorator_attributes_override_the_formatter() {
        let html = render(
            "hello\n",
            Some("plaintext"),
            None,
            &[("pre_class", "custom-class"), ("highlight_lines", "1")],
        );

        assert!(html.contains("custom-class"), "{html}");
        assert!(html.contains("background-color: #3b4252;"), "{html}");
    }

    #[test]
    fn a_light_theme_decorator_picks_the_light_line_background() {
        let html = render(
            "hello\n",
            Some("plaintext"),
            None,
            &[("theme", "github_light"), ("highlight_lines", "1")],
        );

        assert!(html.contains("background-color: #e7eaf0;"), "{html}");
    }

    #[test]
    fn a_theme_decorator_ignores_the_case_of_the_name() {
        let html = render("hello\n", Some("plaintext"), None, &[("theme", "Dracula")]);

        assert!(html.contains("background-color: #282a36;"), "{html}");
    }

    #[test]
    fn escapes_decorator_attributes_in_the_rendered_html() {
        let injection = "x\" onmouseover=\"alert(1)";
        let html = render(
            "hello\n",
            Some("plaintext"),
            None,
            &[
                ("pre_class", injection),
                ("highlight_lines", "1"),
                ("highlight_lines_class", injection),
                ("highlight_lines_style", injection),
            ],
        );

        assert!(!html.contains("onmouseover=\"alert(1)"), "{html}");
        assert!(html.contains("&quot;"), "{html}");
    }

    #[test]
    fn preserves_decorator_attributes_when_rendering_unsafe() {
        let html = render(
            "hello\n",
            Some("plaintext"),
            None,
            &[
                ("highlight_lines", "1"),
                ("highlight_lines_style", "color: red;"),
            ],
        );

        assert!(html.contains("color: red;"), "{html}");
    }

    #[test]
    fn a_linked_formatter_defaults_the_highlighted_line_class() {
        let formatter = ExFormatterOption::HtmlLinked {
            structure: ExHtmlStructure::Block,
            pre_class: None,
            pre_attrs: Vec::new(),
            code_attrs: Vec::new(),
            highlight_lines: None,
            line_numbers: false,
            header: None,
        };
        let html = render(
            "hello\n",
            Some("plaintext"),
            Some(formatter),
            &[("highlight_lines", "1")],
        );

        assert!(html.contains("highlighted"), "{html}");
    }

    #[test]
    fn an_out_of_range_highlight_line_highlights_nothing() {
        let html = render(
            "hello\n",
            Some("plaintext"),
            None,
            &[("highlight_lines", "5-9")],
        );

        assert!(!html.contains("background-color: #3b4252;"), "{html}");
    }

    #[test]
    fn a_header_opens_before_the_fence_and_closes_after_comrak() {
        let formatter = ExFormatterOption::HtmlLinked {
            structure: ExHtmlStructure::Block,
            pre_class: None,
            pre_attrs: Vec::new(),
            code_attrs: Vec::new(),
            highlight_lines: None,
            line_numbers: false,
            header: header(),
        };
        let fence = render_code_fence(
            "hello\n",
            Some("plaintext"),
            Some(formatter),
            false,
            false,
            ExBudget::default(),
            &CodeFenceMeta::default(),
            &[],
        )
        .unwrap();

        assert!(
            fence
                .html
                .starts_with("<div class=\"snippet\"><button>Copy</button><pre"),
            "{}",
            fence.html
        );
        assert!(!fence.html.contains("</pre>"), "{}", fence.html);
        assert_eq!(fence.close_tag.as_deref(), Some("</div>"));
    }

    #[test]
    fn inline_code_ignores_the_header() {
        let formatter = ExFormatterOption::HtmlInline {
            structure: ExHtmlStructure::Block,
            theme: None,
            pre_class: None,
            pre_attrs: Vec::new(),
            code_attrs: Vec::new(),
            italic: false,
            include_highlights: false,
            highlight_lines: None,
            line_numbers: false,
            header: header(),
        };
        let html = render_inline_code(
            "x = 1",
            "python",
            Some(formatter),
            false,
            false,
            ExBudget::default(),
            &[],
        )
        .unwrap();

        assert!(html.starts_with("<code"), "{html}");
        assert!(!html.contains("snippet"), "{html}");
    }

    #[test]
    fn a_multi_theme_block_resolves_a_decorator_theme_style() {
        let attributes = meta(&[
            ("theme", "github_light"),
            ("highlight_lines", "1"),
            ("highlight_lines_style", "theme"),
        ]);

        let lines =
            multi_theme_highlight_lines(None, &HashMap::new(), None, None, &attributes).unwrap();

        // `:theme` has no meaning to a multi-theme formatter, so the decorator's
        // own theme has to be resolved into a colour here.
        assert!(matches!(
            lines.style,
            Some(ExHtmlInlineHighlightLinesStyle::Style { .. })
        ));
    }

    #[test]
    fn a_theme_decorator_renders_a_multi_theme_block_as_inline() {
        let pre_class = Some("snippet".to_string());
        let pre_attrs = vec![("id".to_string(), ExAttrValue::Value("a".to_string()))];
        let code_attrs = vec![("id".to_string(), ExAttrValue::Value("b".to_string()))];
        let highlight_lines = Some(ExHtmlInlineHighlightLines {
            lines: vec![ExLineSpec::Single(1)],
            style: Some(ExHtmlInlineHighlightLinesStyle::Theme),
            class: Some("selected".to_string()),
        });
        let multi_themes = ExFormatterOption::HtmlMultiThemes {
            structure: ExHtmlStructure::Block,
            themes: Default::default(),
            default_theme: Some("light-dark()".to_string()),
            css_variable_prefix: None,
            pre_class: pre_class.clone(),
            pre_attrs: pre_attrs.clone(),
            code_attrs: code_attrs.clone(),
            italic: true,
            include_highlights: true,
            highlight_lines: highlight_lines.clone(),
            line_numbers: true,
            header: header(),
        };
        let inline = ExFormatterOption::HtmlInline {
            structure: ExHtmlStructure::Block,
            theme: None,
            pre_class,
            pre_attrs,
            code_attrs,
            italic: true,
            include_highlights: true,
            highlight_lines,
            line_numbers: true,
            header: header(),
        };
        let theme = [("theme", "dracula")];

        let html = render("hello\n", Some("plaintext"), Some(multi_themes), &theme);

        assert!(html.contains("background-color: #282a36;"), "{html}");
        assert_eq!(
            html,
            render("hello\n", Some("plaintext"), Some(inline), &theme)
        );
    }

    #[test]
    fn passes_decorator_attributes_through_for_the_formatter_to_escape() {
        // `lumis-core` escapes every attribute value it writes. Escaping here
        // as well rendered a quote as `&amp;quot;`.
        let style = "color: red;\" onmouseover=\"alert(1)";
        let class = "line\" onmouseover=\"alert(1)";
        let attributes = meta(&[
            ("highlight_lines", "1"),
            ("highlight_lines_style", style),
            ("highlight_lines_class", class),
        ]);

        let inline = inline_highlight_lines(&attributes, None).unwrap();
        assert!(matches!(
            inline.style,
            Some(ExHtmlInlineHighlightLinesStyle::Style { style: written }) if written == style
        ));
        assert_eq!(inline.class.as_deref(), Some(class));

        let linked = linked_highlight_lines(&attributes).unwrap();
        assert_eq!(linked.class, class);
    }
}
