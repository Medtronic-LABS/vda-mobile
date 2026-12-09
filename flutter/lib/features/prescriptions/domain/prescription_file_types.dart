/// The prescription files the patient may send (VdaTab.tsx:459-483, 1027-1033).
library;

/// The file types the PWA accepts, compared in lower case. KNOWN ISSUE #45 (copied): the error text
/// names PDF, JPG and PNG only, but WEBP is accepted too.
const allowedPrescriptionMimeTypes = ['application/pdf', 'image/jpeg', 'image/jpg', 'image/png', 'image/webp'];

/// The types offered in the file chooser (the PWA input's `accept`, VdaTab.tsx:1031).
const prescriptionPickerExtensions = ['jpg', 'jpeg', 'png', 'webp', 'pdf'];

/// 10 MiB; a file of exactly this size is allowed (`file.size > 10 * 1024 * 1024`).
const prescriptionMaxBytes = 10 * 1024 * 1024;

/// The MIME type for a file name's extension, as a browser reports `file.type`; empty when unknown.
String mimeTypeForExtension(String? extension) => switch (extension?.toLowerCase()) {
  'pdf' => 'application/pdf',
  'jpg' || 'jpeg' => 'image/jpeg',
  'png' => 'image/png',
  'webp' => 'image/webp',
  _ => '',
};
