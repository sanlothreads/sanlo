# Implementation Plan: Product Image URL Preview

## Overview

Implementation language: Dart (Flutter). The plan builds the `ImageUrlPreview` widget and the pure `classifyImageUrl` function first, integrates them into the admin product form with controller-keyed rows, then adds test helpers, widget and example tests, and property tests. Glados is already listed in `pubspec.yaml` under `dev_dependencies` (`glados: ^1.1.6`), so property tests use Glados and no parameterized fallback is needed. The plan ends with `flutter analyze` and `flutter test`. All test sub-tasks are optional.

## Tasks

- [x] 1. Build the ImageUrlPreview widget and URL classifier
  - [x] 1.1 Implement `classifyImageUrl` and eligibility types
    - Create `lib/features/admin/presentation/widgets/image_url_preview.dart`
    - Add sealed `ImageUrlEligibility` with `ImageUrlEmpty`, `ImageUrlInvalid`, `ImageUrlValid(normalized)`
    - Add `normalizeImageUrl` (trim) and `classifyImageUrl` using `Uri.tryParse`, accepting only `http`/`https` with a non-empty host, never throwing
    - Add the `ImageProviderFactory` typedef
    - _Requirements: 3.1, 3.4, 4.1, 4.2, 4.3, 4.4_

  - [x] 1.2 Implement the `ImageUrlPreview` stateful widget
    - In the same file, add `ImageUrlPreview` with `controller`, `size` (default 52), `debounce` (default 500 ms) and optional `imageProviderFactory` (default `NetworkImage`, wrapped in `ResizeImage` for thumbnail decoding)
    - State holds `_timer`, `_lastSeen`, `_committed`, `_eligibility`, `_provider`
    - `initState`: classify the initial text synchronously, create the provider if valid, then add the listener
    - `_onChanged`: ignore unchanged normalized text, cancel and restart the debounce timer, capture text at listener time
    - `_commit`: guard on `mounted` and on `next == _committed`, then classify, create or clear the provider, `setState`
    - `didUpdateWidget`: re-subscribe and re-evaluate when the controller changes
    - `dispose`: cancel timer, remove listener
    - Build Placeholder, Loading (via `frameBuilder`), Loaded (`BoxFit.cover`, `ClipRRect`) and Error (via `errorBuilder` and for invalid URLs) using `ImagePlaceholder`, `AppColors`, `AppRadius`; keep width equal to height; add `Semantics` labels
    - Use `ValueKey(_committed)` on the `Image` so a new URL gets a fresh stream
    - _Requirements: 1.3, 1.4, 2.1, 2.2, 2.4, 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 5.1, 5.2, 5.3, 7.5_

- [x] 2. Integrate the preview into the product form
  - [x] 2.1 Update `_imageUrlsSection()` in `admin_product_form_screen.dart`
    - Add `key: ObjectKey(_urlControllers[i])` to the per-row `Padding` that is the direct child of the `Column`
    - Insert `ImageUrlPreview(controller: _urlControllers[i])` and `SizedBox(width: AppSpacing.sm)` as the first Row children, to the left of the `TextFormField`
    - Set the Row `crossAxisAlignment` to `CrossAxisAlignment.start`
    - Add an optional `ImageProviderFactory` pass-through on the screen (default `NetworkImage`) so form-level tests can inject providers
    - Leave the validator, `_save`, add/remove handlers, entity, model and repository unchanged
    - _Requirements: 1.1, 1.2, 1.4, 5.1, 6.1, 6.2, 6.3, 7.1, 7.2, 7.3, 7.4_

- [ ] 3. Checkpoint - Ensure the code compiles
  - Ensure all tests pass, ask the user if questions arise.

- [x] 4. Add test helpers
  - [x] 4.1 Create shared image provider helpers
    - Create `test/helpers/image_provider_helpers.dart`
    - Add a transparent 1x1 PNG byte constant and a succeeding `MemoryImage` provider
    - Add a never-completing provider backed by an uncompleted `Completer` to hold Loading
    - Add a failing provider that triggers `errorBuilder`
    - Add a recording factory that stores requested URLs and exposes a call count
    - _Requirements: 3.2, 3.3, 3.5, 6.3_

- [x] 5. Add widget and example tests
  - [x] 5.1 Write example tests for `classifyImageUrl` and `normalizeImageUrl`
    - Create `test/features/admin/presentation/widgets/image_url_classifier_test.dart`
    - Cover empty, whitespace-only, valid (including padded and uppercase scheme) and invalid inputs (no scheme, `ftp`, `javascript:`, `file:`, `data:`, empty host, malformed)
    - _Requirements: 3.1, 3.4, 4.1, 4.2, 4.3, 4.4_

  - [x] 5.2 Write widget tests for `ImageUrlPreview`
    - Create `test/features/admin/presentation/widgets/image_url_preview_test.dart`
    - Cover Placeholder on empty text, size between 48 and 56 with width equal to height, Loading, Loaded with `BoxFit.cover`, Error from a failing provider, Error for an invalid URL with zero factory calls, return to Placeholder when cleared
    - Cover debounce boundaries (499 ms vs 500 ms, and a restart at 400 ms), dispose cancelling a pending timer, and controller swap through `didUpdateWidget`
    - _Requirements: 1.3, 2.1, 2.2, 2.4, 3.1, 3.2, 3.3, 3.4, 3.5, 3.6_

  - [x] 5.3 Write widget tests for `AdminProductFormScreen`
    - Create or extend `test/features/admin/presentation/screens/admin_product_form_screen_test.dart` with a mocked `AdminProductsCubit` (`mocktail`/`bloc_test`)
    - Cover add mode (one Placeholder preview), adding a URL field, preview positioned left of the field, edit mode with valid, invalid and empty URLs, removing the first of three rows with no extra factory calls (guards the `ObjectKey`), the `Enter image URL` validator, and save with a failed preview submitting the trimmed non-empty list with no dialog
    - _Requirements: 1.1, 1.2, 1.4, 5.1, 5.2, 5.3, 6.1, 6.2, 6.3, 7.1, 7.2, 7.5_

- [x] 6. Add property tests (Glados)
  - [x] 6.1 Write property test for URL classification
    - Create `test/features/admin/presentation/widgets/image_url_classifier_property_test.dart`
    - **Property 1: Classification depends only on the trimmed text**
    - **Validates: Requirements 3.1, 3.4, 4.1, 4.2, 4.3, 4.4**

  - [x] 6.2 Write property test for fetch eligibility and state
    - Create `test/features/admin/presentation/widgets/image_url_preview_property_test.dart`
    - **Property 2: Fetch happens only for valid URLs, and the visible state follows the normalized URL**
    - **Validates: Requirements 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 4.1, 5.2, 5.3**

  - [x] 6.3 Write property test for debounce coalescing
    - Same file as 6.2
    - **Property 3: Debounce coalesces edits**
    - **Validates: Requirements 2.1, 2.2**

  - [x] 6.4 Write property test for per-row edit isolation
    - Create `test/features/admin/presentation/screens/admin_product_form_screen_property_test.dart`
    - **Property 4: Edits are isolated per row**
    - **Validates: Requirements 2.3**

  - [x] 6.5 Write property test for disposal cancelling pending work
    - Same file as 6.4
    - **Property 5: Disposal cancels pending work**
    - **Validates: Requirements 2.4**

  - [x] 6.6 Write property test for row removal binding
    - Same file as 6.4
    - **Property 6: Row removal preserves preview-to-controller binding**
    - **Validates: Requirements 6.1, 6.2, 6.3**

  - [x] 6.7 Write property test for equivalent text not refetching
    - Same file as 6.2
    - **Property 7: Equivalent text does not refetch**
    - **Validates: Requirements 2.2, 6.3**

  - [x] 6.8 Write property test for one preview per row
    - Same file as 6.4
    - **Property 8: One preview per row**
    - **Validates: Requirements 1.1, 1.2**

- [ ] 7. Final verification
  - [ ] 7.1 Run `flutter analyze` and `flutter test`
    - Run `flutter analyze` and fix any issues in the touched files
    - Run `flutter test` (single run, no watch mode) and fix any failures
    - Ensure all tests pass, ask the user if questions arise.
    - _Requirements: 7.1, 7.2, 7.3, 7.4_

## Notes

- Tasks marked with `*` are optional and can be skipped for a faster MVP
- Each task references specific requirements for traceability
- Glados is confirmed present in `pubspec.yaml` dev_dependencies, so property tests use it
- Property tests that share a file are placed in separate waves to avoid write conflicts
- Layout, color and scope requirements (7.3, 7.4) are verified by example tests or code review, not PBT

## Task Dependency Graph

```json
{
  "waves": [
    { "id": 0, "tasks": ["1.1"] },
    { "id": 1, "tasks": ["1.2"] },
    { "id": 2, "tasks": ["2.1", "4.1"] },
    { "id": 3, "tasks": ["5.1", "5.2", "5.3", "6.1", "6.2", "6.4"] },
    { "id": 4, "tasks": ["6.3", "6.5"] },
    { "id": 5, "tasks": ["6.7", "6.6"] },
    { "id": 6, "tasks": ["6.8"] },
    { "id": 7, "tasks": ["7.1"] }
  ]
}
```
