# Requirements Document

## Introduction

The admin product form (`lib/features/admin/presentation/screens/admin_product_form_screen.dart`) lets an admin enter up to 6 product image URLs, each held in a controller in `_urlControllers` and rendered by `_imageUrlsSection()`. This feature adds an inline thumbnail preview to the left of every image URL text field, so the admin can confirm that each URL resolves to an image before saving. The feature changes only the presentation of this form. Persistence, the product entity and model, other screens, and the existing non-empty URL validator remain unchanged.

## Glossary

- **Product_Form**: The admin product form screen in `admin_product_form_screen.dart`, used in add and edit modes.
- **URL_Field_Row**: One Row in `_imageUrlsSection()` containing a preview thumbnail, a URL text field, and the optional remove button.
- **URL_Controller**: A `TextEditingController` in `_urlControllers` that holds the text of one image URL field.
- **Preview_Thumbnail**: The square widget, 48 to 56 logical pixels per side, placed to the left of a URL text field that displays the preview state for that field's URL.
- **Normalized_URL**: The text of a URL_Controller after leading and trailing whitespace is removed.
- **Valid_Image_URL**: A Normalized_URL that parses as an absolute URI with scheme `http` or `https` and a non-empty host, and contains no whitespace.
- **Debounce_Interval**: 500 milliseconds of no text change in a URL_Controller.
- **Placeholder_State**: Preview_Thumbnail state showing a neutral image placeholder icon.
- **Loading_State**: Preview_Thumbnail state showing a progress spinner.
- **Error_State**: Preview_Thumbnail state showing an error indicator icon.
- **Loaded_State**: Preview_Thumbnail state showing the fetched image.

## Requirements

### Requirement 1: Inline thumbnail per URL field

**User Story:** As an admin, I want a thumbnail next to each image URL field, so that I can see what each URL points to without leaving the form.

#### Acceptance Criteria

1. THE Product_Form SHALL render one Preview_Thumbnail inside each URL_Field_Row.
2. THE Product_Form SHALL position the Preview_Thumbnail to the left of the URL text field within the same Row.
3. THE Preview_Thumbnail SHALL have a width and height between 48 and 56 logical pixels, with width equal to height.
4. WHEN the admin adds a URL field, THE Product_Form SHALL render a Preview_Thumbnail in Placeholder_State in the new URL_Field_Row.

### Requirement 2: Debounced preview loading

**User Story:** As an admin, I want the preview to update after I stop typing or pasting, so that the form does not fetch images on every keystroke.

#### Acceptance Criteria

1. WHEN the text of a URL_Controller changes, THE Product_Form SHALL restart the Debounce_Interval for that URL_Controller.
2. WHEN the Debounce_Interval elapses without further text changes, THE Product_Form SHALL evaluate the Normalized_URL of that URL_Controller and update the corresponding Preview_Thumbnail.
3. WHEN the text of a URL_Controller changes, THE Product_Form SHALL leave the Preview_Thumbnails of the other URL_Controllers unchanged.
4. WHEN a URL_Field_Row is removed or the Product_Form is disposed, THE Product_Form SHALL cancel any pending debounce timer for the affected URL_Controller.

### Requirement 3: Preview states

**User Story:** As an admin, I want clear visual states in the preview, so that I know whether an image is empty, loading, loaded, or broken.

#### Acceptance Criteria

1. WHILE the Normalized_URL of a URL_Controller is empty, THE Preview_Thumbnail SHALL display Placeholder_State.
2. WHILE the image for a Valid_Image_URL is being fetched, THE Preview_Thumbnail SHALL display Loading_State.
3. WHEN the image for a Valid_Image_URL finishes loading, THE Preview_Thumbnail SHALL display Loaded_State with the image fitted to cover the thumbnail area.
4. IF the Normalized_URL is non-empty and is not a Valid_Image_URL, THEN THE Preview_Thumbnail SHALL display Error_State without attempting a network request.
5. IF the image fetch for a Valid_Image_URL fails, THEN THE Preview_Thumbnail SHALL display Error_State.
6. WHEN the Normalized_URL becomes empty after the Debounce_Interval, THE Preview_Thumbnail SHALL return to Placeholder_State.

### Requirement 4: URL eligibility and trimming

**User Story:** As an admin, I want only safe web URLs to be previewed, so that unsupported inputs do not trigger loads.

#### Acceptance Criteria

1. THE Product_Form SHALL attempt to load a preview only for a Valid_Image_URL.
2. THE Product_Form SHALL derive the Normalized_URL by removing leading and trailing whitespace from the URL_Controller text before validating and loading.
3. IF the Normalized_URL uses a scheme other than `http` or `https`, THEN THE Preview_Thumbnail SHALL display Error_State.
4. IF the Normalized_URL has an empty host, THEN THE Preview_Thumbnail SHALL display Error_State.

### Requirement 5: Add and edit modes

**User Story:** As an admin, I want previews in both add and edit modes, so that I can verify URLs when creating or editing a product.

#### Acceptance Criteria

1. WHEN the Product_Form opens in add mode, THE Product_Form SHALL render one URL_Field_Row with a Preview_Thumbnail in Placeholder_State.
2. WHEN the Product_Form opens in edit mode for a product with existing image URLs, THE Product_Form SHALL load the preview for each pre-filled URL_Controller that holds a Valid_Image_URL.
3. WHEN the Product_Form opens in edit mode, THE Product_Form SHALL display Error_State for each pre-filled non-empty URL_Controller that does not hold a Valid_Image_URL.

### Requirement 6: Row removal consistency

**User Story:** As an admin, I want each preview to stay tied to its own URL field when I remove a row, so that the thumbnails never show the wrong image.

#### Acceptance Criteria

1. WHEN the admin removes a URL_Field_Row, THE Product_Form SHALL remove the Preview_Thumbnail of that row and retain each remaining Preview_Thumbnail with its own URL_Controller.
2. WHEN the admin removes a URL_Field_Row, THE Product_Form SHALL display for each remaining row the preview state that corresponds to the Normalized_URL of that row's URL_Controller.
3. WHEN the admin removes a URL_Field_Row, THE Product_Form SHALL avoid re-fetching images for the remaining rows whose Normalized_URL is unchanged.

### Requirement 7: Scope and unchanged behavior

**User Story:** As a maintainer, I want the feature scoped to the form's presentation, so that data handling and other screens remain unaffected.

#### Acceptance Criteria

1. THE Product_Form SHALL continue to validate each URL text field with the existing non-empty validator, with unchanged behavior and error message.
2. WHEN the admin saves the Product_Form, THE Product_Form SHALL submit the same list of trimmed non-empty image URLs as it does without this feature.
3. THE Product_Form SHALL leave the product entity, the product model, and the persistence layer unchanged.
4. THE feature SHALL leave all screens other than the Product_Form unchanged.
5. IF a preview fetch fails, THEN THE Product_Form SHALL allow the admin to continue editing and saving without a blocking dialog or validation error.
