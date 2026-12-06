# NerdIT-Tech Dev Container features

Dev Container features that NerdIT-Tech publishes to GHCR, and the software factory that maintains them.

## Language

**Feature**:
A Dev Container feature that this repository publishes to GHCR, identified by its `id`. Nothing else in this repository is called a feature.
_Avoid_: feature request, enhancement, plugin

**Published surface**:
The parts of a Feature that a user's `devcontainer.json` or container depends on: the Feature `id`, its options with their types and defaults, its volume names and mount targets, and the paths it installs into.
_Avoid_: API, public interface

## Software factory

**Software factory**:
The GitHub Actions workflows that run Claude agents on this repository to write specs, implement them, and review and fix pull requests. A person decides what to build and merges every pull request.
_Avoid_: bot, automation, pipeline

**Factory base**:
Everything under `.sandcastle/`: the jobs, shared code, prompts, and tests that every repository running the factory shares. It is the package `@nerdit-tech/software-factory`, and it names no repository.
_Avoid_: engine, framework

**Repository config**:
The `.factory/` directory, which holds the one repository's settings for the factory base: tiers, door rules, commands, and prompt context. It imports from the base only through the contract and testing entry points.
_Avoid_: settings, factory config

**Factory role**:
One kind of agent that the factory runs, such as the specifier, implementer, reviewer, or addresser. Each has a prompt, a model, an effort level, and a spend limit.
_Avoid_: agent (reserve for the running process), persona

**Candidate**:
A short issue that describes a change someone wants. It is a note, not a spec, and a person decides whether to ask for a spec.
_Avoid_: feature request, suggestion, ticket

**Spec**:
The body of an issue after the specifier expands it. A spec targets exactly one Feature, or the repository's tooling, and never several Features at once.
_Avoid_: ticket, requirements document, feature request

**Spec scope**:
The behavior that a Spec's user stories, acceptance criteria, and testing decisions require. The Spec's "Out of scope" section is binding. The implementer builds the Spec scope and nothing more, and the reviewer reports anything beyond it.
_Avoid_: requirements, boundary

**Spec template**:
The set and order of sections that a Spec has. A rule picks the template from the Candidate's labels. A bug gets a shorter template than other changes.
_Avoid_: spec format, spec schema

**Stage**:
Where an issue is in the factory's lifecycle. The stage always follows from the issue's labels.
_Avoid_: status, state, phase

**Door**:
A label on a pull request that says how hard the change is to reverse after release. A one-way door changes or creates a Feature's published surface, or touches a protected path. It goes to a person, and is never fixed automatically.
_Avoid_: risk level, severity
