---
layout: home
title: ArchSpec
markdown_styles: false
seo:
  title: "ArchSpec: static analysis for Ruby and Rails architecture"
  full_title: true
  share_title: "ArchSpec: executable architecture specifications for Ruby and Rails"
  share_description: "Write your Rails conventions in one Ruby file. archspec check fails CI when a change breaks one, from a person or a coding agent."
description: Write your Ruby and Rails architecture rules in one file. ArchSpec checks every change in CI with static analysis, like ArchUnit or Packwerk.
permalink: /
hero:
  name: ArchSpec
  text: Executable architecture specifications for Ruby and Rails
  tagline: Write your Rails conventions in one Ruby file, and archspec check fails CI when a change breaks one, whether a person or a coding agent wrote it.
  install:
    command: bundle add archspec --group "development, test"
    label: Copy the command that adds ArchSpec to your Gemfile
---

{::nomarkdown}
{% include archspec/home.html %}
{:/nomarkdown}
