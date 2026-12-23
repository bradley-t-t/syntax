#ifndef SYNTAX_ARENA_H
#define SYNTAX_ARENA_H

#include <stddef.h>
#include <stdbool.h>
#include <tree_sitter/api.h>

/// The memory of one parser, its trees and its cursors, with a hard limit.
///
/// tree-sitter can ask for gigabytes inside a single step, where its own progress callback is not called. So the
/// allocator itself ends the call at the limit: it jumps back out of the parser. What the arena holds is then in no
/// known state, `is_full` is set, and nothing but `syntax_arena_destroy` may be done with it.
typedef struct SyntaxArena {
    /// Bytes mapped for blocks, freed ones included, which the next blocks of their size take.
    size_t used;
    bool is_full;
} SyntaxArena;

SyntaxArena *_Nonnull syntax_arena_new(size_t capacity);
/// Gives everything in it back to the system at once.
void syntax_arena_destroy(SyntaxArena *_Nonnull arena);

/// The calls below are tree-sitter's own, with their memory in `arena`. On a full arena they do nothing.
TSParser *_Nullable syntax_arena_parser(SyntaxArena *_Nonnull arena);
TSTree *_Nullable syntax_arena_parse(
    SyntaxArena *_Nonnull arena, TSParser *_Nonnull parser, const TSLanguage *_Nonnull language,
    const TSRange *_Nullable ranges, uint32_t range_count, const TSTree *_Nullable old_tree, TSInput input, TSParseOptions options);
void syntax_arena_edit(SyntaxArena *_Nonnull arena, TSTree *_Nonnull tree, const TSInputEdit *_Nonnull edit);
void syntax_arena_delete_tree(SyntaxArena *_Nonnull arena, TSTree *_Nonnull tree);
/// `options` must outlive the cursor.
TSQueryCursor *_Nullable syntax_arena_cursor(
    SyntaxArena *_Nonnull arena, const TSQuery *_Nonnull query, TSNode node, uint32_t start_byte, uint32_t end_byte,
    uint32_t open_match_limit, const TSQueryCursorOptions *_Nonnull options);
bool syntax_arena_next_match(SyntaxArena *_Nonnull arena, TSQueryCursor *_Nonnull cursor, TSQueryMatch *_Nonnull match);
void syntax_arena_delete_cursor(SyntaxArena *_Nonnull arena, TSQueryCursor *_Nonnull cursor);

#endif
