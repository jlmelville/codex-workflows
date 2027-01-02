---
name: cpp-development
description: Use when writing, changing, or reviewing C++ in any project. Check direct includes in public and private headers, templates, and implementation files.
---

# C++ Development

In each hand-maintained C++ file in scope, include the public header that declares
each symbol the file uses directly. A supported umbrella header or wrapper counts
for the names it promises to expose. Avoid dependencies on include order, accidental
transitive includes, and private headers of third-party libraries.

Review template bodies explicitly, including those the build never instantiates.
A file can pass both compilation and include analysis while relying on an indirect
include.

## Check the affected files

Use the target's compilation database or actual build flags, including the C++
standard, defines, and include paths. Scale the checks to the change and project.

- Keep public and private headers self-contained. For each affected header, compile
  a translation unit whose only include is that header. Exercise representative
  instantiations when name lookup depends on template arguments.
- For portability, check affected files with both libstdc++ and libc++ where
  available. Two compilers can use the same standard library. Where supported,
  run a separate strict libc++ check with `-D_LIBCPP_REMOVE_TRANSITIVE_INCLUDES`
  in CI only. Keep the flag out of shipped headers and normal build settings.
- For optional include analysis, pass headers explicitly to `clang-tidy` as C++
  inputs (`-x c++-header` if needed). Its `misc-include-cleaner` check reports
  only the main file, even with a header filter. For an additions-only preview, run
  `clang-include-cleaner --disable-remove --print=changes` on one file at a time.
  Review suggestions, especially removals, against supported configurations and
  public wrappers. Handle generated and vendored code through the generator or
  the project's vendor update process.
