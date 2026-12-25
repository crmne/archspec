---
title: Components
seo:
  title: Component structure rules
nav_order: 8
description: Use ArchSpec component rules to require selected directories to stay empty and report files that violate an intentional project boundary.
---

# Components

Use this rule when the architecture decision is "this kind of code should not exist here at all."

```ruby
component(:services, in: "app/services/**/*.rb")
  .must_be_empty(because: "behavior belongs on models")
```

Rule id: `components.empty`

Every file that lands in the component fails the check:

```text
[error] services must stay empty [components.empty]

app/services/create_user.rb:1:1

  → 1 │ class CreateUser
      │ ^
    2 │   def perform

  note: app/services/create_user.rb belongs to services
  reason: behavior belongs on models
```

The `because:` reason is optional but recommended. It appears in the failure
and tells the reader where the code should go instead. Like every rule reason,
it stays outside the diagnostic fingerprint.

## When To Use It

Use it when a convention bans a whole category of objects. Vanilla Rails in
the 37signals style has no service objects, form objects, or policy objects;
`architecture :vanilla_rails` uses this rule for those directories. See the
[Vanilla Rails guide]({% link _guides/vanilla-rails.md %}).

It also helps during migrations: once a legacy directory has been emptied,
`must_be_empty` keeps it empty.

## Unmatched Paths

Use this rule when a component is built from exact file paths and a renamed or deleted file must fail the check.

```ruby
component :core, in: %w[app/models/user.rb app/models/gone.rb]

no_unmatched_paths because: "a renamed file must update Archspec.rb"
```

Rule id: `components.unmatched_path`

Each exact path in `in:` that matches no analyzed file fails the check. The error points at the line of `Archspec.rb` that declares the path:

```text
[error] app/models/gone.rb in core matches no analyzed file [components.unmatched_path]

Archspec.rb:1:1

  → 1 │ component :core, in: %w[app/models/user.rb app/models/gone.rb]
      │ ^
    2 │ no_unmatched_paths because: "a renamed file must update Archspec.rb"

  note: app/models/gone.rb
  reason: a renamed file must update Archspec.rb
```

The rule is off until you add `no_unmatched_paths`. Without it, a missing path passes.

Things to know:

- Blank entries, such as an empty last line in a list file, are skipped.
- Glob patterns are never reported, even when they match nothing. A component such as `app/services/**/*.rb` can stay empty on purpose.
- A path to a directory, or to a file that ArchSpec does not analyze (such as a `.yml` file), is reported, because it gives the component no file.
- Paths read from another file, such as `File.readlines("core_files.txt", chomp: true)`, are checked too. The error points at the `component` line.
- A preset component points at the `architecture` line.
- With the default `source` patterns, ArchSpec does not analyze `Archspec.rb`, so an `# archspec:disable` comment cannot reach a finding there. Use the todo file to accept one.
- `archspec check <paths>` leaves these findings out unless one of the paths contains `Archspec.rb`, such as `archspec check .`.
