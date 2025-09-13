# PII Scrubber Demo App

This is a demonstration iOS app for the DocumentPIIScrubber library. It showcases the PII detection and scrubbing capabilities with a user-friendly interface.

## Features

- **Document Upload**: Select PDF or DOCX files from the Files app
- **Live Preview**: View both original and scrubbed documents side-by-side
- **PII Analytics**: Detailed breakdown of detected PII with confidence scores
- **Export Options**: Export PII data as JSON or PropertyList formats
- **Real-time Processing**: See the scrubbing process in action

## How to Use

1. **Launch the App**: Open the DocumentPIIScrubberDemo app on your iOS device or simulator
2. **Select Document**: Tap "Select Document" to choose a PDF or DOCX file
3. **View Original**: The app will display a preview of your selected document
4. **Strip PII**: Tap the "Strip PII" button to process the document
5. **View Results**: See the scrubbed document with PII replaced by tokens
6. **Analyze Data**: Tap "View PII Data" to see detailed analytics

## Supported File Types

- **PDF**: Full support with high-quality rendering
- **DOCX**: Basic support with web-based preview

## PII Detection

The app automatically detects:
- Names (using Natural Language framework)
- Email addresses
- Phone numbers
- Physical addresses
- Organizations
- Custom terms (configurable)

## Testing the App

To test the app effectively, try uploading documents that contain:
- Personal names
- Email addresses (e.g., john@example.com)
- Phone numbers (various formats)
- Physical addresses
- Company names

## Technical Details

- **Minimum iOS Version**: 13.0+
- **Frameworks Used**: SwiftUI, PDFKit, WebKit, DocumentPIIScrubber
- **Architecture**: MVVM with ObservableObject for state management
- **File Handling**: Secure file access with proper sandboxing

## Sample Test Document

For testing purposes, you can create a simple text document with the following content and save it as a PDF:

```
John Smith
123 Main Street
Anytown, ST 12345
john.smith@example.com
(555) 123-4567

Dear John,

Thank you for your interest in our services. We have received your application and will review it shortly.

Best regards,
Jane Doe
Acme Corporation
jane.doe@acme.com
(555) 987-6543
```

This document contains multiple types of PII that the app should detect and scrub.

## Troubleshooting

- **File Access Issues**: Make sure to grant the app permission to access files
- **Unsupported Formats**: Only PDF and DOCX files are currently supported
- **Large Files**: Very large documents may take longer to process
- **Memory Issues**: The app handles memory management automatically

## Next Steps

This demo app showcases the core functionality of the DocumentPIIScrubber library. You can extend it by:
- Adding support for more document formats
- Implementing batch processing
- Adding custom PII detection patterns
- Integrating with cloud storage services
- Adding document comparison features
