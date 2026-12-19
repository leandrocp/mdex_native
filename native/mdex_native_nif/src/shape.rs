use comrak::nodes::{AstNode, NodeValue, TableAlignment};
use comrak::Options;

#[derive(Clone, Copy)]
pub enum Format {
    Html,
    Xml,
    CommonMark,
}

pub fn renderable<'a>(root: &'a AstNode<'a>, format: Format, options: &Options) -> bool {
    match format {
        Format::Html => html_renderable(root),
        Format::Xml => root.descendants().all(xml_renderable),
        Format::CommonMark => commonmark_tree_renderable(root, options),
    }
}

pub fn pad_table_alignments<'a>(root: &'a AstNode<'a>) {
    for node in root.descendants() {
        if !matches!(node.data().value, NodeValue::Table(_)) {
            continue;
        }

        let cells = node
            .children()
            .filter(|row| matches!(row.data().value, NodeValue::TableRow(_)))
            .map(|row| row.children().count())
            .max()
            .unwrap_or(0);

        if let NodeValue::Table(ref mut table) = node.data_mut().value {
            if table.alignments.len() < cells {
                table.alignments.resize(cells, TableAlignment::None);
            }
        }
    }
}

fn value_is<'a>(node: Option<&'a AstNode<'a>>, test: fn(&NodeValue) -> bool) -> bool {
    node.is_some_and(|node| test(&node.data().value))
}

fn grandparent<'a>(node: &'a AstNode<'a>) -> Option<&'a AstNode<'a>> {
    node.parent().and_then(|parent| parent.parent())
}

fn html_renderable<'a>(root: &'a AstNode<'a>) -> bool {
    let mut stack = vec![root];

    while let Some(node) = stack.pop() {
        match node.data().value {
            NodeValue::TableCell
                if !value_is(node.parent(), |v| matches!(v, NodeValue::TableRow(_)))
                    || !value_is(grandparent(node), |v| matches!(v, NodeValue::Table(_))) =>
            {
                return false
            }
            NodeValue::GridTableCell(_)
                if !value_is(node.parent(), |v| matches!(v, NodeValue::GridTableRow(_)))
                    || !value_is(grandparent(node), |v| matches!(v, NodeValue::GridTable(_))) =>
            {
                return false
            }
            NodeValue::Image(_)
            | NodeValue::LinkReferenceDefinition(_)
            | NodeValue::CommentInline(_)
            | NodeValue::MultilineComment(_)
            | NodeValue::BlockId(_) => continue,
            _ => (),
        }

        stack.extend(node.children());
    }

    true
}

fn xml_renderable<'a>(node: &'a AstNode<'a>) -> bool {
    !matches!(node.data().value, NodeValue::TableCell) || grandparent(node).is_some()
}

fn commonmark_tree_renderable<'a>(root: &'a AstNode<'a>, options: &Options) -> bool {
    let wikilinks = options.extension.wikilinks_title_before_pipe
        || options.extension.wikilinks_title_after_pipe;
    let mut stack = vec![root];

    while let Some(node) = stack.pop() {
        if !commonmark_renderable(node, options) {
            return false;
        }

        match node.data().value {
            NodeValue::Escaped => continue,
            NodeValue::WikiLink(_) if wikilinks => continue,
            _ => (),
        }

        stack.extend(node.children());
    }

    true
}

fn commonmark_renderable<'a>(node: &'a AstNode<'a>, options: &Options) -> bool {
    let table = options.extension.table;
    let grid_table = options.extension.grid_table;

    match node.data().value {
        NodeValue::Item(_) => value_is(node.parent(), |v| matches!(v, NodeValue::List(_))),
        NodeValue::DescriptionDetails => in_description_list(node, grid_table),
        NodeValue::DescriptionItem(_) => {
            !node
                .children()
                .any(|child| matches!(child.data().value, NodeValue::DescriptionTerm))
                || in_description_list(node, grid_table)
        }
        NodeValue::TableCell if table => {
            value_is(node.parent(), |v| matches!(v, NodeValue::TableRow(_)))
                && (!value_is(
                    node.parent(),
                    |v| matches!(v, NodeValue::TableRow(row) if row.header),
                ) || node.next_sibling().is_some()
                    || value_is(grandparent(node), |v| matches!(v, NodeValue::Table(_))))
        }
        NodeValue::GridTable(_) if grid_table => node.children().all(|row| {
            matches!(row.data().value, NodeValue::GridTableRow(_))
                && row
                    .children()
                    .all(|cell| matches!(cell.data().value, NodeValue::GridTableCell(_)))
        }),
        NodeValue::GridTableRow(_) if grid_table => {
            value_is(node.parent(), |v| matches!(v, NodeValue::GridTable(_)))
        }
        _ => true,
    }
}

fn in_description_list<'a>(node: &'a AstNode<'a>, grid_table: bool) -> bool {
    for ancestor in node.ancestors().skip(1) {
        match ancestor.data().value {
            NodeValue::DescriptionList => return true,
            NodeValue::GridTableCell(_) if grid_table && formatted_alone(ancestor) => return false,
            _ => (),
        }
    }

    false
}

fn formatted_alone<'a>(cell: &'a AstNode<'a>) -> bool {
    value_is(cell.parent(), |v| matches!(v, NodeValue::GridTableRow(_)))
        && value_is(grandparent(cell), |v| matches!(v, NodeValue::GridTable(_)))
}
