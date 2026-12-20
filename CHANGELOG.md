# Changelog

Use this release with MDEx 0.16.0 or later. MDEx 0.15.2 and earlier define the modules that this release takes from mdex_core, so `mix release` stops with `Duplicated modules` and some errors raise `KeyError`. To avoid this, run `mix deps.update mdex` to get MDEx 0.15.3, which keeps mdex_native 0.4.0. Or add `{:mdex_native, "0.4.0"}` to your `mix.exs`.

### Breaking Changes

- mdex_native requires Elixir 1.16 or later, as its dependency rustler_precompiled 0.10.1 does. On Elixir 1.15, keep `{:mdex_native, "0.4.0"}`. Mix then picks rustler_precompiled 0.10.1 and warns that it requires Elixir 1.16, and the NIF still loads. Add `{:rustler_precompiled, "~> 0.9.0"}` to remove the warning.

### Features

- `MDExNative` implements the `MDEx.Parser` behaviour of mdex_core. It has the names of MDEx: `to_html/2` and `to_xml/2` take Markdown or a document, `to_markdown/2` takes a document, and each has a bang variant. With `validate_options!/1` and `parse_document/2`, they return the `MDEx` node structs and exceptions. They return `{:error, %NimbleOptions.ValidationError{}}` for invalid options and `{:error, %MDEx.InvalidInputError{reason: :invalid_type}}` for a source of the wrong type, and the bang variants raise that exception. `to_html/2`, `to_xml/2` and `to_markdown/2` also take a node or a non-empty list of nodes, such as `%MDEx.Heading{}`, and render it as a document that holds it, as MDEx does.
- Add `MDExNative.safe_html/1` and `MDExNative.safe_html/2`, which sanitize HTML with Ammonia and take the options and defaults of `MDEx.safe_html/2`: `escape: [content: true, curly_braces_in_code: true]`, and `sanitize:` as in `MDEx.Options`: `nil` for `MDEx.Options.default_sanitize_options/0`, a keyword list or a map merged over them, `:clean` for ammonia's own allowlists, and `false` to turn the sanitizer off. `nil` and `[]` give the same HTML as `MDEx.safe_html/2`.

### Bug Fixes

- `MDExNative.anchorize/1` and `MDExNative.dangerous_url?/1` return a result for a binary that is not valid UTF-8, as mdex_pure does, where they raised `ArgumentError`.
- A hand-built document that stopped the NIF with `ErlangError` (`:nif_panicked`) returns `{:error, %MDEx.DecodeError{}}`, as mdex_pure does: a `MDEx.TableCell` outside a `MDEx.TableRow` of a `MDEx.Table` or a `MDEx.GridTableCell` outside a `MDEx.GridTableRow` of a `MDEx.GridTable` in HTML, a `MDEx.TableCell` directly in the document in XML, a `MDEx.ListItem` outside a `MDEx.List` or a `MDEx.DescriptionDetails` outside a `MDEx.DescriptionList` in Markdown, and a `:nodes` that is an improper list. A hand-built `MDEx.Table` with fewer `alignments` than cells in a row, or a `MDEx.GridTable` with fewer `columns` than its cells read, renders to HTML, and the `MDEx.Table` also to XML, with no alignment for a missing entry.
- `MDExNative.to_markdown/2` with `extension: [grid_table: true]` returns `{:error, %MDEx.DecodeError{}}` for a hand-built `MDEx.GridTable` whose cells comrak cannot lay out, where it stopped the NIF with `ErlangError` or rendered text that depends on the cell's content: a cell with `colspan: 0` or `rowspan: 0`, a cell past the last of its `columns` or its rows, or an aligned column that starts where the cells on the table's alignment line end.

### Deprecations

- `MDExNative.Comrak`, its `MDExNative.Comrak.*` node structs and the `MDExNative.InvalidInputError`, `MDExNative.ParseTimeExceededError`, `MDExNative.ParseMemoryExceededError` and `MDExNative.SyntaxHighlightError` exceptions are deprecated. They keep working as in 0.4.0. To migrate, call `MDExNative.to_html/2` in place of `markdown_to_html/2` and `document_to_html/2`, `MDExNative.to_xml/2` in place of `markdown_to_xml/2` and `document_to_xml/2`, `MDExNative.to_markdown/2` in place of `document_to_commonmark/2`, and the function of the same name on `MDExNative` for the others, and match on the `MDEx` structs and exceptions. The new functions drop the trailing line ending of the result, as MDEx does, so they return one `\n` less than the deprecated ones.
- `MDExNative.Options` is deprecated with `MDExNative.Comrak`, which still takes it. The functions of `MDExNative` take `MDEx.Options` from mdex_core, as a struct, a keyword list or a map. To migrate, replace `MDExNative.Options.validate!/1` with `MDEx.Options.validate!/1`.
- `MDExNative.Ammonia.safe_html/2` is deprecated. It keeps working as in 0.4.0. To migrate, call `MDExNative.safe_html(html, escape: [content: false])`, which returns the same HTML, and write `escape_content:` and `escape_curly_braces_in_code:` as `escape: [content: ..., curly_braces_in_code: ...]`.
- The `sanitize:` forms `:default` and `{:custom, map}`, and keyword lists merged over ammonia's defaults, are deprecated with `MDExNative.Options`, `MDExNative.Comrak` and `MDExNative.Ammonia.safe_html/2`, which keep their 0.4.0 results. The functions of `MDExNative` take the `sanitize:` of `MDEx.Options`, which refuses `{:custom, map}` and merges a keyword list over `MDEx.Options.default_sanitize_options/0`. Each old form has a new one with the same HTML:
  - `:default` becomes `:clean`.
  - `{:custom, map}` and a 0.4.0 keyword list `keys` become `Keyword.merge(MDEx.Options.clean_sanitize_options() ++ [link_rel: nil], keys)`.
  - In a map, `tags: %{set: a, add: b, rm: c}` becomes `tags: a, add_tags: b, rm_tags: c`, and the same holds for `clean_content_tags`, `tag_attributes`, `tag_attribute_values`, `generic_attribute_prefixes`, `generic_attributes`, `url_schemes` and `allowed_classes`. `set_tag_attribute_values: %{set: a, add: b, rm: c}` becomes `set_tag_attribute_values: a, set_tag_attribute_value: b, rm_set_tag_attribute_value: c`. `link_rel`, `url_relative`, `strip_comments`, `id_prefix` and `filter_style_properties` keep their names. Leave out a key that is `nil`.

## [0.4.0](https://github.com/leandrocp/mdex_native/compare/v0.3.8...v0.4.0) (2026-12-16)

### Features

- **Breaking:** Introduce MDExNative.Options in [\#186](https://github.com/leandrocp/mdex_native/pull/186)
- `MDExNative.Options.validate!/1` returns a struct that every `MDExNative.Comrak` function takes without validating it again.

### Breaking Changes

- Invalid options now return `{:error, %NimbleOptions.ValidationError{}}`. To migrate, fix the option based on the error message.
- `nil` is refused except for string options and `budget` limits. To migrate, leave the option out.
- `MDExNative.Comrak.options/0` is removed. To migrate, use `MDExNative.options()`.

## [0.3.8](https://github.com/leandrocp/mdex_native/compare/v0.3.7...v0.3.8) (2026-12-13)

### Features

- Keep Lumis CSS variables through filter_style_properties in [\#183](https://github.com/leandrocp/mdex_native/pull/183)

### Bug Fixes

- Return errors for invalid input in [\#180](https://github.com/leandrocp/mdex_native/pull/180)
- Reject heading levels outside 1 to 6 in [\#179](https://github.com/leandrocp/mdex_native/pull/179)

### Dependencies

- Update lumis to 6.6.0 in [\#184](https://github.com/leandrocp/mdex_native/pull/184)

## [0.3.7](https://github.com/leandrocp/mdex_native/compare/v0.3.6...v0.3.7) (2026-12-09)

### Features

- Add render grid_table_width_unit option in [\#175](https://github.com/leandrocp/mdex_native/pull/175)
- Add parse leave_link_reference_definitions option in [\#176](https://github.com/leandrocp/mdex_native/pull/176)

### Dependencies

- Update comrak to 1.4.0 in [\#173](https://github.com/leandrocp/mdex_native/pull/173)

## [0.3.6](https://github.com/leandrocp/mdex_native/compare/v0.3.5...v0.3.6) (2026-12-04)

### Features

- Read code fence decorators with lumis-core in [\#149](https://github.com/leandrocp/mdex_native/pull/149)

### Dependencies

- Upgrade Comrak to 1.3 in [\#167](https://github.com/leandrocp/mdex_native/pull/167)
- Update Lumis to lumis-core 6.5.0 in [\#172](https://github.com/leandrocp/mdex_native/pull/172)

## [0.3.5](https://github.com/leandrocp/mdex_native/compare/v0.3.4...v0.3.5) (2026-11-27)

### Features

- **lumis:** Render the formatter's header around code blocks in [\#165](https://github.com/leandrocp/mdex_native/pull/165)

## [0.3.4](https://github.com/leandrocp/mdex_native/compare/v0.3.3...v0.3.4) (2026-11-24)

### Features

- Add `extension: [grid_table: true]` for Pandoc-style grid tables, with the `GridTable`, `GridTableRow`, `GridTableCell`, and `GridTableColumn` AST nodes, and `render: [grid_table_widths: true]` to write their column widths.
- Add `extension: [math_dollars: true, math_dollars_block: true]` and the `MathBlock` AST node for `$$` display math.
- Add `extension: [ofm_block_ids: true]` and the `BlockId` AST node for Obsidian block IDs (`^name`).
- Add `render: [attributes: true]`, which with `render: [unsafe: true]` renders parsed attributes on headings, code blocks, and inline code too. `document_to_commonmark/2` writes attributes back.

### Security

- Include Comrak's fixes for quadratic-time parsing ([GHSA-7f8r-4rh5-vr5h](https://github.com/kivikakk/comrak/security/advisories/GHSA-7f8r-4rh5-vr5h)) and its limits on nesting depth and output amplification.

### Dependencies

- Upgrade Comrak to 1.2 in [\#160](https://github.com/leandrocp/mdex_native/pull/160)

### Compatibility

- AST adapters must handle the new `BlockId`, `GridTable`, `GridTableRow`, `GridTableCell`, `GridTableColumn`, and `MathBlock` nodes.
- See the [Comrak changelog](https://github.com/kivikakk/comrak/blob/main/CHANGELOG.md) for parsing changes and other details in Comrak 1.x.

## [0.3.3](https://github.com/leandrocp/mdex_native/compare/v0.3.2...v0.3.3) (2026-11-23)

### Bug Fixes

- **nif:** Ship precompiled Linux NIFs without static TLS in [\#161](https://github.com/leandrocp/mdex_native/pull/161)

### Dependencies

- Update Lumis core and WASM runtime in [\#152](https://github.com/leandrocp/mdex_native/pull/152) and [\#159](https://github.com/leandrocp/mdex_native/pull/159)

## [0.3.2](https://github.com/leandrocp/mdex_native/compare/v0.3.1...v0.3.2) (2026-11-14)

### Bug Fixes

- Build linux-gnu NIFs against glibc 2.28 in [\#148](https://github.com/leandrocp/mdex_native/pull/148)

### Dependencies

- **deps:** Update Lumis core and WASM runtime in [\#139](https://github.com/leandrocp/mdex_native/pull/139)

## [0.3.1](https://github.com/leandrocp/mdex_native/compare/v0.3.0...v0.3.1) (2026-10-31)

### Features

- Add `budget: [parse_memory: bytes]` to cap the heap a parse may use. By @ericmj in [\#129](https://github.com/leandrocp/mdex_native/pull/129)
- Highlight inline code with Lumis via a trailing `{:lang}` marker or a `language-*` class. Disable with `syntax_highlight: [inline_code: false]`. In [\#132](https://github.com/leandrocp/mdex_native/pull/132)
- Highlight inline code with Syntect too. In [\#133](https://github.com/leandrocp/mdex_native/pull/133)

### Bug Fixes

- An unknown Syntect theme name no longer panics. In [\#133](https://github.com/leandrocp/mdex_native/pull/133)
- Lumis diff fences keep the line background across the marker and injected tokens. In [\#135](https://github.com/leandrocp/mdex_native/pull/135)

## [0.3.0](https://github.com/leandrocp/mdex_native/compare/v0.2.14...v0.3.0) (2026-10-29)

### Breaking Changes

- `MDExNative.Comrak.parse_document/2`, `markdown_to_html/2`, `markdown_to_xml/2`, `document_to_html/2`, `document_to_xml/2`, and `document_to_commonmark/2` now return `{:ok, result}` or `{:error, exception}`. To keep the old behavior, call the new bang variants. In [\#123](https://github.com/leandrocp/mdex_native/pull/123)

### Features

- Add `extension: [ofm_comments: true]` and the `CommentInline` / `MultilineComment` AST nodes. Comments are omitted from HTML but preserved in CommonMark and XML.
- Add `extension: [ofm_callouts: true]` and the `Callout` / `CalloutTitle` AST nodes, including metadata, Markdown titles, and fold state.
- Preserve wikilink embeds (`![[url]]`) in `WikiLink.embed` and CommonMark/XML output. HTML renders embeds as links. Set `extension: [wikilinks_ignore_embeds: true]` to leave embeds as literal text.
- Add a top-level `budget: [parse_time: milliseconds]` option that bounds Comrak's parse in `parse_document/2`, `markdown_to_html/2`, and `markdown_to_xml/2`. Running out returns `{:error, %MDExNative.ParseTimeExceededError{}}` without partial output; the bang variants raise it. Omitting `budget`, or setting `parse_time` to `nil` or `0`, means no limit. In [\#122](https://github.com/leandrocp/mdex_native/pull/122)

### Security

- Include Comrak's fix for quadratic HTML table-cell rendering (GHSA-j7hq-qg5v-47jq).

### Dependencies

- Upgrade Comrak to 0.59 in [\#119](https://github.com/leandrocp/mdex_native/pull/119)

### Compatibility

- Downstream AST adapters (including MDEx's Comrak converter) must handle `Callout`, `CalloutTitle`, `CommentInline`, and `MultilineComment`, and preserve the new `WikiLink.embed` field. Wikilink XML now includes `embed="true"` or `embed="false"`.

## [0.2.14](https://github.com/leandrocp/mdex_native/compare/v0.2.13...v0.2.14) (2026-10-28)

### Bug Fixes

- Fall back to plain text when Lumis highlighting fails in [\#114](https://github.com/leandrocp/mdex_native/pull/114)

### Dependencies

- Update Lumis core to 6.0 in [\#118](https://github.com/leandrocp/mdex_native/pull/118)

## [0.2.13](https://github.com/leandrocp/mdex_native/compare/v0.2.12...v0.2.13) (2026-10-23)

### Features

- Lumis highlight doesn't require the :lumis package in [\#88](https://github.com/leandrocp/mdex_native/pull/88)

### Bug Fixes

- Cache Syntect adapters by theme across renders (#102)


## [0.2.12](https://github.com/leandrocp/mdex_native/compare/v0.2.11...v0.2.12) (2026-10-19)

### Bug Fixes

- **nif:** Bump MSRV and Rustler in [\#101](https://github.com/leandrocp/mdex_native/pull/101)

### Dependencies

- Update Comrak to 0.56.0 in [\#94](https://github.com/leandrocp/mdex_native/pull/94)

## [0.2.11](https://github.com/leandrocp/mdex_native/compare/v0.2.10...v0.2.11) (2026-10-04)

### Bug Fixes

- Forward Lumis highlighting budgets in [\#89](https://github.com/leandrocp/mdex_native/pull/89)

### Performance Improvements

- Strip symbols from the release NIF in [\#87](https://github.com/leandrocp/mdex_native/pull/87)

### Documentation

- Add an architecture overview in [\#84](https://github.com/leandrocp/mdex_native/pull/84)

## [0.2.10](https://github.com/leandrocp/mdex_native/compare/v0.2.9...v0.2.10) (2026-09-29)

### Features

- Render node attributes in HTML output by @leandrocp in [#76](https://github.com/leandrocp/mdex_native/pull/76)
- Update Lumis to 0.10 by @leandrocp in [#82](https://github.com/leandrocp/mdex_native/pull/82)

### Bug Fixes

- Configure the Lumis store on first use, not only at startup by @leandrocp in [#79](https://github.com/leandrocp/mdex_native/pull/79)
- Cache compiled parsers under the Lumis data directory by @leandrocp in [#80](https://github.com/leandrocp/mdex_native/pull/80)

### Documentation

- Link the upstream comrak source used in formatter by @leandrocp in [#78](https://github.com/leandrocp/mdex_native/pull/78)

## [0.2.9](https://github.com/leandrocp/mdex_native/compare/v0.2.8...v0.2.9) (2026-09-24)

### Features

- Update comrak to 0.55.0 by @leandrocp in [#65](https://github.com/leandrocp/mdex_native/pull/65)
- **perf:** Render Markdown faster by @leandrocp in [#71](https://github.com/leandrocp/mdex_native/pull/71)
- Lumis WASM runtime and parsers from Hex by @leandrocp in [#59](https://github.com/leandrocp/mdex_native/pull/59)

### Bug Fixes

- Declare children on Escaped AST nodes by @leandrocp in [#70](https://github.com/leandrocp/mdex_native/pull/70)

### Documentation

- Clarify precompiled artifact compatibility by @leandrocp in [#67](https://github.com/leandrocp/mdex_native/pull/67)
- Lumis 0.9 by @leandrocp in [#75](https://github.com/leandrocp/mdex_native/pull/75)

## [0.2.8](https://github.com/leandrocp/mdex_native/compare/v0.2.7...v0.2.8) (2026-08-13)

### Features

- Update lumis v0.13 by @leandrocp in [#53](https://github.com/leandrocp/mdex_native/pull/53)

## 0.2.7 (2026-08-03)

<!-- Release notes generated using configuration in .github/release.yml at main -->

## What's Changed
* docs: Document Comrak AST modules by @leandrocp in https://github.com/leandrocp/mdex_native/pull/44
* fix: reset Lumis state between code fences by @lobo-tuerto in https://github.com/leandrocp/mdex_native/pull/47

## New Contributors
* @lobo-tuerto made their first contribution in https://github.com/leandrocp/mdex_native/pull/47

**Full Changelog**: https://github.com/leandrocp/mdex_native/compare/v0.2.6...v0.2.7

## [0.2.6](https://github.com/leandrocp/mdex_native/compare/v0.2.5...v0.2.6) (2026-07-17)


### Features

* update comrak ([#42](https://github.com/leandrocp/mdex_native/issues/42)) ([fb5462a](https://github.com/leandrocp/mdex_native/commit/fb5462a4c6d68e3da40f51f6991fb47e4d63c213))

## [0.2.5](https://github.com/leandrocp/mdex_native/compare/v0.2.4...v0.2.5) (2026-07-08)


### Features

* update comrak v0.53 ([#40](https://github.com/leandrocp/mdex_native/issues/40)) ([7e239ba](https://github.com/leandrocp/mdex_native/commit/7e239ba01ca72190119a5c473ef0f13add150fae))
* Reduce comrak features to only ones used by @josevalim

### Bug Fixes

* bump minimum rustler_precompiled ([#37](https://github.com/leandrocp/mdex_native/issues/37)) ([36bd51c](https://github.com/leandrocp/mdex_native/commit/36bd51c809b9107ba2e2eb373b7f024064ba1f2d)), closes [#33](https://github.com/leandrocp/mdex_native/issues/33)
* render attrs on pre tag for html multi themes formatter ([#39](https://github.com/leandrocp/mdex_native/issues/39)) ([05204c9](https://github.com/leandrocp/mdex_native/commit/05204c9b3e532ca555746e45a5bddd7bcb1d379d))

## [0.2.4](https://github.com/leandrocp/mdex_native/compare/v0.2.3...v0.2.4) (2026-07-03)


### Bug Fixes

* preserve curly braces ([#36](https://github.com/leandrocp/mdex_native/issues/36)) ([7cd5eae](https://github.com/leandrocp/mdex_native/commit/7cd5eae43fdd515e23fdc622d6c3dcba03a8d032))


### Documentation

* cloudflare source example ([917a54f](https://github.com/leandrocp/mdex_native/commit/917a54f3c2e6c1dd503f132ba920f27ab25ed6e5))

## [0.2.3](https://github.com/leandrocp/mdex_native/compare/v0.2.2...v0.2.3) (2026-06-29)


### Features

* cloudflare mirror ([#28](https://github.com/leandrocp/mdex_native/issues/28)) ([f249b57](https://github.com/leandrocp/mdex_native/commit/f249b57329b6ee317bdb6e670ae446e2898402a5))


### Bug Fixes

* avoid leaking escaped tag literals ([cbd927f](https://github.com/leandrocp/mdex_native/commit/cbd927fb5061b488de8d90a8ef6df65718ca1fe6))
* **lumis:** sanitize decorator attributes ([7738ff4](https://github.com/leandrocp/mdex_native/commit/7738ff428a54058ea0a3293eb2e17b5f4c953e2d))
* **lumis:** unbounded Lumis highlight_lines ranges ([798a363](https://github.com/leandrocp/mdex_native/commit/798a363b4339f6f7162ec8437c4c9f9b5ae6fbf3))
* stack-safe comrak document conversion ([947696c](https://github.com/leandrocp/mdex_native/commit/947696c47bc22bea5dffc0f78c946fa6b70ce183))

## [0.2.2](https://github.com/leandrocp/mdex_native/compare/v0.2.1...v0.2.2) (2026-06-19)


### Features

* add `MDExNative.Comrak.dangerous_url?` ([#24](https://github.com/leandrocp/mdex_native/issues/24)) ([d05d02b](https://github.com/leandrocp/mdex_native/commit/d05d02bc954d5f869c2619c442f46da0bca70757))


### Documentation

* expose changelog ([487cb1c](https://github.com/leandrocp/mdex_native/commit/487cb1c6a32ba51b1fc9ee8cabe666bb46c73cfb))

## [0.2.1](https://github.com/leandrocp/mdex_native/compare/v0.2.0...v0.2.1) (2026-06-15)


### Features

* expose sanitization options ([#19](https://github.com/leandrocp/mdex_native/issues/19)) ([45b7d0f](https://github.com/leandrocp/mdex_native/commit/45b7d0f37e95cf49caa99eca6c4630b2dcb68b6e))

## [0.2.0](https://github.com/leandrocp/mdex_native/compare/v0.1.5...v0.2.0) (2026-06-12)


### ⚠ BREAKING CHANGES

* adopt the `l-` prefix on token class https://github.com/leandrocp/lumis/pull/952

### Features

* update lumis ([#17](https://github.com/leandrocp/mdex_native/issues/17)) ([b285d88](https://github.com/leandrocp/mdex_native/commit/b285d88530d17ae3d969ae191b05f27d02826a8d))

## [0.1.5](https://github.com/leandrocp/mdex_native/compare/v0.1.4...v0.1.5) (2026-06-08)


### Features

* choose syntax highlighter at compile-time ([#16](https://github.com/leandrocp/mdex_native/issues/16)) ([c4aecc2](https://github.com/leandrocp/mdex_native/commit/c4aecc2fa1288613f728a7f041a32d9669f9a67b))


### Documentation

* project description ([8a240a2](https://github.com/leandrocp/mdex_native/commit/8a240a287d9c494c5b390dffe1e73621a326bd22))

## [0.1.4](https://github.com/leandrocp/mdex_native/compare/v0.1.3...v0.1.4) (2026-06-06)


### Features

* add syntect syntax highlighter ([#12](https://github.com/leandrocp/mdex_native/issues/12)) ([57b7619](https://github.com/leandrocp/mdex_native/commit/57b76192eee2f44642c7c968495a2a0be02cfa87))

## [0.1.3](https://github.com/leandrocp/mdex_native/compare/v0.1.2...v0.1.3) (2026-06-06)


### Features

* explicit :syntax_highlight with :engine ([#11](https://github.com/leandrocp/mdex_native/issues/11)) ([b334d35](https://github.com/leandrocp/mdex_native/commit/b334d3529f9c34ecf166b34c0086be089e93305b))


### Documentation

* main page ([9ca4ae9](https://github.com/leandrocp/mdex_native/commit/9ca4ae9aa1f63c9e9ed1bdc1f2afc8e849cc9b2d))
* Update documentation for Comrak options mapping ([#10](https://github.com/leandrocp/mdex_native/issues/10)) ([0811ce8](https://github.com/leandrocp/mdex_native/commit/0811ce8c08c0ac04b5e43ceede76c27c11262af3)) by @josevalim

## [0.1.2](https://github.com/leandrocp/mdex_native/compare/v0.1.1...v0.1.2) (2026-06-05)


### Bug Fixes

* use From trait for Sourcepos ([#7](https://github.com/leandrocp/mdex_native/issues/7)) ([43a7424](https://github.com/leandrocp/mdex_native/commit/43a74243d7c1aa314f650d28d8adb2258d12b78e))

## [0.1.1](https://github.com/leandrocp/mdex_native/compare/v0.1.0...v0.1.1) (2026-06-05)


### Bug Fixes

* **deps:** optional rustler ([ca2b873](https://github.com/leandrocp/mdex_native/commit/ca2b873052bd8b66cd8c54bdb46f4fcf15460c80))

## 0.1.0 (2026-06-04)

### Features

- Initial release of `MDExNative`.
- Add Comrak Markdown parsing and rendering through `MDExNative.Comrak`.
- Add Ammonia HTML sanitization through `MDExNative.Ammonia`.
- Add Lumis syntax highlighting support through the native `LumisAdapter`.
