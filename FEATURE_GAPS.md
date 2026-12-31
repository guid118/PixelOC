# Feature Gaps and Candidate Roadmap

This document records known limitations and possible additions based on the current `src/UI` tree. It is an inventory for discussion, not a commitment that every candidate will be implemented. Confirm behavior in the supported GTNH/OpenComputers runtime before describing a feature as verified.

## Confirmed development gaps

- **Multiline labels and wrapping:** `Label` currently draws a single line and truncates it to its width. Wrapping and multiline layout are not implemented.
- **Pane drawing and clipping efficiency:** Pane rendering uses temporary GPU buffers. The project identifies more efficient drawing and clipping as planned work, particularly for nested and scrolling panes.
- **Regression coverage:** The host harness exercises only a small portion of the library. Expand it alongside fixes, especially for scrolling, nested panes, clipping, event cleanup, and non-origin coordinates.
- **In-game verification:** `ScrollPane` and `Scene` are implemented, but host mocks do not verify their behavior against GTNH/OpenComputers GPU, input, or timing semantics.

## Candidate widget types

These controls are not present as dedicated widget classes in the current source inventory. Add them only when they solve a concrete use case; some may be out of scope or composable from existing controls.

- **Radio button / radio group:** Mutually exclusive choices, complementing the existing independent `CheckBox` and `ToggleButton` controls.
- **Dropdown / select control:** A compact way to choose one option from a list. `ListView` exists, but there is no collapsed select/dropdown control.
- **Multiline text area:** Keyboard-editable text with line breaks, navigation across lines, and vertical scrolling. `TextField` is single-line and sanitizes line breaks; label wrapping alone would not provide text editing.
- **Dialog / modal:** A managed message, confirmation, or input overlay with clear focus and dismissal behavior.
- **Menu / context menu:** A menu model and interaction pattern for commands; there is no dedicated menu widget today.
- **Table / grid / tree view:** Structured, multi-column or hierarchical data presentation. `ListView` covers a basic scrolling single-column list, not these richer data views.

## Cross-cutting capabilities to consider

- **Keyboard focus and navigation:** `TextField` manages its own focus and keyboard input, but `Scene` dispatches touch and scroll events rather than providing general focus traversal or keyboard navigation between controls.
- **Flexible layout:** `Box`, `HBox`, and `VBox` provide basic fixed-size horizontal/vertical placement with spacing and padding. Grow/shrink sizing, alignment, and responsive layout are not represented in those classes.
- **Interaction and lifecycle consistency:** New widgets should follow a common event, redraw, focus, and cleanup model, with host regression coverage and target-runtime verification where feasible.

## Existing components (do not mistake for missing types)

The current source includes `Region`, `ColoredRegion`, `Label`; `Button`, `CheckBox`, `Draggable`, `ListView`, `ProgressBar`, `ScrollBar`, `TextField`, `ToggleButton`; and `Pane`, `Box`, `HBox`, `VBox`, `ScrollPane`, `TabPane`. `Scene` and color/palette utilities are also present. Presence in the source tree is not proof of complete behavior or in-game verification.

## Suggested order

1. Improve tests and verify current scrolling, nested-pane, clipping, and scene behavior before expanding the control set.
2. Implement label wrapping/multiline rendering and improve pane drawing/clipping efficiency.
3. Choose new widgets from actual UI needs; a radio group, dropdown, or multiline text area are practical candidates to assess first.
4. Treat dialogs, menus, richer data views, keyboard navigation, and flexible layout as separate design decisions rather than assumed requirements.

