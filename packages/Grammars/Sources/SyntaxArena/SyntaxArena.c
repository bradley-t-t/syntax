#include "SyntaxArena.h"
#include <setjmp.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>

/// A block over `LARGEST_SMALL` bytes has a mapping of its own, and this in front of it.
typedef struct Large {
    struct Large *next, *previous;
    size_t mapped;
    size_t padding;
} Large;

/// Smaller blocks come from chunks. All blocks of a chunk have one size, so a block needs no header.
enum {
    CHUNK = 64 * 1024,
    PAGE = 16 * 1024,
    LARGEST_SMALL = 16 * 1024,
    /// Every 16 bytes up to 512, then four sizes for each doubling.
    CLASS_COUNT = 32 + 5 * 4,
};

typedef struct FreeBlock {
    struct FreeBlock *next;
} FreeBlock;

typedef struct {
    FreeBlock *free;
    char *next, *end;
} SizeClass;

typedef struct {
    SyntaxArena shared;
    size_t capacity;
    /// Address space for all the chunks there can be. The system backs a page once it is first written.
    char *chunks;
    size_t chunk_count;
    uint8_t *class_of_chunk;
    SizeClass classes[CLASS_COUNT];
    Large *large;
    jmp_buf full;
} Arena;

/// The arena of the call running on this thread. Outside one, tree-sitter has the usual allocator. What tree-sitter
/// frees inside a call was always made inside one.
static _Thread_local Arena *current;

static void *required(void *block, size_t size) {
    // tree-sitter does not check for a failed allocation.
    if (!block && size > 0) abort();
    return block;
}

static void leave_full(void) {
    current->shared.is_full = true;
    _longjmp(current->full, 1);
}

static void take(size_t size) {
    if (size > current->capacity || current->shared.used > current->capacity - size) leave_full();
    current->shared.used += size;
}

static void *map(size_t size) {
    void *memory = mmap(NULL, size, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON | MAP_NORESERVE, -1, 0);
    return memory == MAP_FAILED ? NULL : memory;
}

static unsigned class_for(size_t size) {
    if (size <= 512) return size == 0 ? 0 : (unsigned)((size - 1) / 16);
    unsigned doubling = 63 - (unsigned)__builtin_clzll(size - 1);
    return 32 + (doubling - 9) * 4 + (unsigned)((size - 1) >> (doubling - 2)) - 4;
}

static size_t size_of_class(unsigned class) {
    if (class < 32) return (class + 1) * 16;
    unsigned doubling = 9 + (class - 32) / 4;
    return (size_t)(5 + (class - 32) % 4) << (doubling - 2);
}

static bool is_small(const void *block) {
    return (uintptr_t)block - (uintptr_t)current->chunks < current->capacity;
}

static unsigned class_of(const void *block) {
    return current->class_of_chunk[((uintptr_t)block - (uintptr_t)current->chunks) / CHUNK];
}

static size_t size_of(const void *block) {
    return is_small(block) ? size_of_class(class_of(block)) : ((const Large *)block)[-1].mapped - sizeof(Large);
}

static void *small_block(unsigned class) {
    SizeClass *blocks = &current->classes[class];
    if (blocks->free) {
        FreeBlock *block = blocks->free;
        blocks->free = block->next;
        return block;
    }
    size_t size = size_of_class(class);
    if ((size_t)(blocks->end - blocks->next) < size) {
        if ((current->chunk_count + 1) * CHUNK > current->capacity) leave_full();
        // A node of the parser's stack is 232 bytes, and letting go of a long chain of them takes one call inside
        // another for each. So its chunk counts for those calls' share of the thread's stack too.
        take(class == class_for(232) ? CHUNK + CHUNK / 2 : CHUNK);
        current->class_of_chunk[current->chunk_count] = (uint8_t)class;
        blocks->next = current->chunks + current->chunk_count * CHUNK;
        blocks->end = blocks->next + CHUNK;
        current->chunk_count += 1;
    }
    void *block = blocks->next;
    blocks->next += size;
    return block;
}

static void *large_block(size_t size) {
    if (size > current->capacity) leave_full();
    size_t mapped = (size + sizeof(Large) + PAGE - 1) / PAGE * PAGE;
    take(mapped);
    Large *block = map(mapped);
    if (!block) leave_full();
    *block = (Large){ .next = current->large, .mapped = mapped };
    if (current->large) current->large->previous = block;
    current->large = block;
    return block + 1;
}

static void *arena_malloc(size_t size) {
    if (!current) return required(malloc(size), size);
    return size <= LARGEST_SMALL ? small_block(class_for(size)) : large_block(size);
}

static void *arena_calloc(size_t count, size_t size) {
    if (!current) return required(calloc(count, size), count * size);
    void *block = arena_malloc(count * size);
    // A new mapping is zero already.
    if (count * size <= LARGEST_SMALL) memset(block, 0, count * size);
    return block;
}

static void arena_free(void *block) {
    if (!current || !block) {
        free(block);
    } else if (is_small(block)) {
        SizeClass *blocks = &current->classes[class_of(block)];
        ((FreeBlock *)block)->next = blocks->free;
        blocks->free = block;
    } else {
        Large *large = (Large *)block - 1;
        if (large->next) large->next->previous = large->previous;
        if (large->previous) large->previous->next = large->next;
        else current->large = large->next;
        current->shared.used -= large->mapped;
        munmap(large, large->mapped);
    }
}

static void *arena_realloc(void *block, size_t size) {
    if (!current) return required(realloc(block, size), size);
    if (!block) return arena_malloc(size);
    size_t had = size_of(block);
    if (size <= had && size >= had / 2) return block;
    void *moved = arena_malloc(size);
    memcpy(moved, block, size < had ? size : had);
    arena_free(block);
    return moved;
}

__attribute__((constructor)) static void install(void) {
    ts_set_allocator(arena_malloc, arena_calloc, arena_realloc, arena_free);
}

SyntaxArena *syntax_arena_new(size_t capacity) {
    Arena *arena = required(calloc(1, sizeof(Arena)), sizeof(Arena));
    arena->capacity = capacity / CHUNK * CHUNK;
    arena->chunks = map(arena->capacity);
    arena->class_of_chunk = calloc(arena->capacity / CHUNK, 1);
    // tree-sitter could not go on without them either.
    required(arena->chunks, 1);
    required(arena->class_of_chunk, 1);
    return &arena->shared;
}

void syntax_arena_destroy(SyntaxArena *shared) {
    Arena *arena = (Arena *)shared;
    for (Large *block = arena->large; block;) {
        Large *next = block->next;
        munmap(block, block->mapped);
        block = next;
    }
    munmap(arena->chunks, arena->capacity);
    free(arena->class_of_chunk);
    free(arena);
}

/// Runs `call` with its memory in the arena. A call that fills the arena is left where it was.
#define IN_ARENA(arena, call)                    \
    do {                                         \
        if ((arena)->is_full) break;             \
        current = (Arena *)(arena);              \
        if (_setjmp(current->full) == 0) {       \
            call;                                \
        }                                        \
        current = NULL;                          \
    } while (0)

TSParser *syntax_arena_parser(SyntaxArena *arena) {
    TSParser *volatile parser = NULL;
    IN_ARENA(arena, parser = ts_parser_new());
    return parser;
}

static TSTree *parse(
    TSParser *parser, const TSLanguage *language, const TSRange *ranges, uint32_t range_count,
    const TSTree *old_tree, TSInput input, TSParseOptions options
) {
    if (!ts_parser_set_language(parser, language)) return NULL;
    if (!ts_parser_set_included_ranges(parser, ranges, range_count)) return NULL;
    TSTree *tree = ts_parser_parse_with_options(parser, old_tree, input, options);
    // Puts down a parse that was cut short, and what it held.
    if (!tree) ts_parser_reset(parser);
    return tree;
}

TSTree *syntax_arena_parse(
    SyntaxArena *arena, TSParser *parser, const TSLanguage *language, const TSRange *ranges, uint32_t range_count,
    const TSTree *old_tree, TSInput input, TSParseOptions options
) {
    TSTree *volatile tree = NULL;
    IN_ARENA(arena, tree = parse(parser, language, ranges, range_count, old_tree, input, options));
    return arena->is_full ? NULL : tree;
}

void syntax_arena_edit(SyntaxArena *arena, TSTree *tree, const TSInputEdit *edit) {
    IN_ARENA(arena, ts_tree_edit(tree, edit));
}

void syntax_arena_delete_tree(SyntaxArena *arena, TSTree *tree) {
    IN_ARENA(arena, ts_tree_delete(tree));
}

static TSQueryCursor *cursor(
    const TSQuery *query, TSNode node, uint32_t start_byte, uint32_t end_byte, uint32_t open_match_limit,
    const TSQueryCursorOptions *options
) {
    TSQueryCursor *cursor = ts_query_cursor_new();
    ts_query_cursor_set_match_limit(cursor, open_match_limit);
    ts_query_cursor_set_byte_range(cursor, start_byte, end_byte);
    ts_query_cursor_exec_with_options(cursor, query, node, options);
    return cursor;
}

TSQueryCursor *syntax_arena_cursor(
    SyntaxArena *arena, const TSQuery *query, TSNode node, uint32_t start_byte, uint32_t end_byte,
    uint32_t open_match_limit, const TSQueryCursorOptions *options
) {
    TSQueryCursor *volatile made = NULL;
    IN_ARENA(arena, made = cursor(query, node, start_byte, end_byte, open_match_limit, options));
    return arena->is_full ? NULL : made;
}

bool syntax_arena_next_match(SyntaxArena *arena, TSQueryCursor *cursor, TSQueryMatch *match) {
    volatile bool found = false;
    IN_ARENA(arena, found = ts_query_cursor_next_match(cursor, match));
    return found;
}

void syntax_arena_delete_cursor(SyntaxArena *arena, TSQueryCursor *cursor) {
    IN_ARENA(arena, ts_query_cursor_delete(cursor));
}
