---
title: Components
seo:
  title: Component structure rules
nav_order: 8
description: Use ArchSpec component rules to require selected directories to stay empty, or every file to belong to exactly one component, and report files that violate an intentional project boundary.
---

# Components

## Empty Components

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

### When To Use It

Use it when a convention bans a whole category of objects. Vanilla Rails in
the 37signals style has no service objects, form objects, or policy objects;
`architecture :vanilla_rails` uses this rule for those directories. See the
[Vanilla Rails guide]({% link _guides/vanilla-rails.md %}).

It also helps during migrations: once a legacy directory has been emptied,
`must_be_empty` keeps it empty.

## Partition

Use this rule when every file must belong to exactly one of a list of components.

```ruby
component :billing, in: "app/billing/**/*.rb"
component :catalog, in: "app/catalog/**/*.rb"
component :shared, in: "app/**/shared/**/*.rb"

partition :billing, :catalog, :shared
```

Rule id: `components.partition`

Declare each component before the `partition` line. A file that belongs to none
of the listed components fails:

```text
[error] app/jobs/sync_job.rb belongs to no component in the partition [components.partition]

app/jobs/sync_job.rb:1:1

  → 1 │ class SyncJob
      │ ^
    2 │ end
```

A file that belongs to more than one listed component fails too:

```text
[error] app/billing/shared/money.rb belongs to more than one component in the partition: billing, shared [components.partition]

app/billing/shared/money.rb:1:1

  → 1 │ class Money
      │ ^
    2 │ end
```

Components that are not in the list do not count. Ownership through `in:`,
`namespace:`, `descendants_of:` and `constants:` counts the same.

Only analyzed files are checked: the `source` set, which defaults to
`app/**/*.rb`, `lib/**/*.rb`, `packs/*/app/**/*.rb` and `engines/*/app/**/*.rb`,
plus the glob of every declared component, listed or not. So a component such
as `component :specs, in: "spec/**/*.rb"` that is not in the list makes every
spec file fail. Widen `source` to check other folders.

A finding does not list every component in the partition, so its todo entry
stays accepted when you add a component to the list or remove one, unless that
component owns the file.

### When To Use It

Use it in a modular monolith or a pack layout, where a new pack or folder that
nobody declared would otherwise get no checks.
