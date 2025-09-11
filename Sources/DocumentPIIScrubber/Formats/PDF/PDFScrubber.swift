import Foundation
import PDFKit
import Vision

#if canImport(UIKit)
    import UIKit
#elseif canImport(AppKit)
    import AppKit
#endif

// MARK: - PDF-Specific Scrubber

/// PDF-specific PII scrubber that handles PDF document processing
public final class PDFScrubber {
    
    internal let piiDetector: PIIDetector
    
    public init(configuration: ScrubberConfiguration = ScrubberConfiguration()) {
        self.piiDetector = PIIDetector(configuration: configuration)
    }
    
    // MARK: - Public API
    
    /// Scrub a PDF file, removing PII and replacing with tokens
    /// - Parameters:
    ///   - inputURL: URL of the input PDF file
    ///   - outputURL: URL where the scrubbed PDF will be saved
    /// - Returns: ScrubResult containing output URL, token map, and statistics
    /// - Throws: Error if scrubbing fails
    public func scrub(inputURL: URL, outputURL: URL) throws -> ScrubResult {
        // Extract file metadata
        let fileAttributes = try? FileManager.default.attributesOfItem(atPath: inputURL.path)
        let fileSize = fileAttributes?[.size] as? Int64
        
        guard let doc = PDFDocument(url: inputURL) else {
            throw DocumentPIIScrubberError.unableToOpenDocument
        }

        // Set document metadata for export
        let metadata = DocumentMetadata(
            fileName: inputURL.lastPathComponent,
            pageCount: doc.pageCount,
            processedDate: Date(),
            fileSize: fileSize
        )
        piiDetector.setDocumentMetadata(metadata)

        // Reset state for new document
        piiDetector.reset()

        let pageCount = doc.pageCount
        var totalPiiCount = 0
        var pageImages: [(image: PlatformImage, boxes: [PiiHit], pageBounds: CGRect)] = []

        // Process each page
        for i in 0..<pageCount {
            guard let page = doc.page(at: i) else { continue }
            let pageBounds = page.bounds(for: .mediaBox)

            // 1) Detect PII on this page with tracking
            let hits = detectPiiWithTracking(on: page, pageNumber: i)
            totalPiiCount += hits.count

            // 2) Render page to image (rasterize so original text is gone)
            let scale = piiDetector.configuration.dpi / 72.0
            let renderSize = CGSize(
                width: pageBounds.width * scale, height: pageBounds.height * scale)
            let image = renderPageToImage(page: page, size: renderSize, scale: scale)

            pageImages.append((image, hits, pageBounds))
        }

        // 3) Write a new PDF with redactions and token text
        try createScrubbedPDF(from: pageImages, outputURL: outputURL)

        return ScrubResult(
            outputURL: outputURL,
            tokenMap: piiDetector.tokenMap,
            pageCount: pageCount,
            piiCount: totalPiiCount
        )
    }
    
    /// Rehydrate text by replacing tokens with original PII
    /// - Parameters:
    ///   - text: Text containing tokens to be replaced
    ///   - tokenMap: Optional custom token map (uses internal map if nil)
    /// - Returns: Text with tokens replaced by original PII
    public func rehydrate(text: String, tokenMap: [String: String]? = nil) -> String {
        return piiDetector.rehydrate(text: text, tokenMap: tokenMap)
    }
    
    /// Clear all stored token mappings and reset counters
    public func reset() {
        piiDetector.reset()
    }
    
    // MARK: - Properties
    
    /// User-defined dictionary for custom PII detection
    public var userDictionary: [String] {
        get { piiDetector.userDictionary }
        set { piiDetector.userDictionary = newValue }
    }
    
    /// Token mapping: token -> original text
    public var tokenMap: [String: String] {
        return piiDetector.tokenMap
    }
    
    /// Configuration for the scrubber
    public var configuration: ScrubberConfiguration {
        get { piiDetector.configuration }
        set { piiDetector.configuration = newValue }
    }
    
    // MARK: - PII Detection
    
    private func detectPiiWithTracking(on page: PDFPage, pageNumber: Int) -> [PiiHit] {
        // Try selectable text first
        if let text = page.string, !text.isEmpty {
            let hits = piiDetector.detectPII(in: text, pageNumber: pageNumber)
            return addBoundingBoxes(to: hits, page: page)
        }

        // Fallback to Vision for scanned PDFs (tracking placeholder)
        return detectPiiInScannedPage(page) // TODO: Add tracking support for Vision
    }
    
    private func addBoundingBoxes(to hits: [PiiHit], page: PDFPage) -> [PiiHit] {
        return hits.map { hit in
            guard let selection = page.selection(for: hit.range) else { return hit }
            let selectionsByLine = selection.selectionsByLine()
            let boxes = selectionsByLine.compactMap {
                $0.bounds(for: page) != .null ? $0.bounds(for: page) : nil
            }
            
            return PiiHit(
                range: hit.range,
                tag: hit.tag,
                original: hit.original,
                token: hit.token,
                boxes: boxes
            )
        }
    }

    private func detectPiiInScannedPage(_ page: PDFPage) -> [PiiHit] {
        // For scanned PDFs, we would use Vision framework
        // This is a simplified implementation - in practice, you'd need to:
        // 1. Convert page to image
        // 2. Use VNRecognizeTextRequest to get text and bounding boxes
        // 3. Run PII detection on the recognized text
        // 4. Map back to page coordinates

        // For now, return empty array
        // TODO: Implement Vision-based detection for scanned PDFs
        return []
    }

    // MARK: - PDF Rendering and Creation

    private func renderPageToImage(page: PDFPage, size: CGSize, scale: CGFloat) -> PlatformImage {
        #if canImport(UIKit)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1.0
            let renderer = UIGraphicsImageRenderer(size: size, format: format)

            return renderer.image { context in
                UIColor.white.setFill()
                context.fill(CGRect(origin: .zero, size: size))

                guard let cgContext = UIGraphicsGetCurrentContext() else { return }
                cgContext.saveGState()
                cgContext.scaleBy(x: scale, y: scale)

                let bounds = page.bounds(for: .mediaBox)
                cgContext.translateBy(x: 0, y: bounds.height)
                cgContext.scaleBy(x: 1, y: -1)
                page.draw(with: .mediaBox, to: cgContext)
                cgContext.restoreGState()
            }
        #elseif canImport(AppKit)
            let image = NSImage(size: size)
            image.lockFocus()

            NSColor.white.setFill()
            NSRect(origin: .zero, size: size).fill()

            guard let cgContext = NSGraphicsContext.current?.cgContext else {
                image.unlockFocus()
                return image
            }

            cgContext.saveGState()
            cgContext.scaleBy(x: scale, y: scale)

            let bounds = page.bounds(for: .mediaBox)
            cgContext.translateBy(x: 0, y: bounds.height)
            cgContext.scaleBy(x: 1, y: -1)
            page.draw(with: .mediaBox, to: cgContext)
            cgContext.restoreGState()

            image.unlockFocus()
            return image
        #endif
    }

    private func createScrubbedPDF(
        from pageImages: [(image: PlatformImage, boxes: [PiiHit], pageBounds: CGRect)],
        outputURL: URL
    ) throws {
        #if canImport(UIKit)
            let pdfMeta = [kCGPDFContextTitle: "Scrubbed PDF"] as CFDictionary

            UIGraphicsBeginPDFContextToFile(outputURL.path, .zero, pdfMeta as? [String: Any])
            defer { UIGraphicsEndPDFContext() }

            for entry in pageImages {
                UIGraphicsBeginPDFPageWithInfo(entry.pageBounds, nil)
                guard let context = UIGraphicsGetCurrentContext() else { continue }

                // Draw rasterized original page
                let image = entry.image
                context.saveGState()
                context.translateBy(x: 0, y: entry.pageBounds.height)
                context.scaleBy(x: 1, y: -1)
                context.draw(image.cgImage!, in: entry.pageBounds)
                context.restoreGState()

                // Draw redaction boxes and tokens
                for hit in entry.boxes {
                    for box in hit.boxes {
                        // Draw opaque redaction box
                        (configuration.redactionColor as! UIColor).setFill()
                        context.fill(box)

                        // Draw token text
                        drawToken(hit.token, in: box, context: context)
                    }
                }
            }
        #elseif canImport(AppKit)
            // macOS PDF creation using Core Graphics - write directly to file
            // Use the bounds of the first page as default, or standard letter size
            let defaultSize = pageImages.first?.pageBounds.size ?? CGSize(width: 612, height: 792)
            var mediaBox = CGRect(origin: .zero, size: defaultSize)
            
            guard let pdfContext = CGContext(outputURL as CFURL, mediaBox: &mediaBox, nil) else {
                throw DocumentPIIScrubberError.renderingFailed
            }
            
            for entry in pageImages {
                pdfContext.beginPDFPage(nil)
                
                // Draw rasterized original page
                let image = entry.image
                pdfContext.saveGState()
                pdfContext.translateBy(x: 0, y: entry.pageBounds.height)
                pdfContext.scaleBy(x: 1, y: -1)
                
                // Convert NSImage to CGImage for drawing
                if let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                    pdfContext.draw(cgImage, in: entry.pageBounds)
                }
                pdfContext.restoreGState()
                
                // Draw redaction boxes and tokens
                for hit in entry.boxes {
                    for box in hit.boxes {
                        // Draw opaque redaction box
                        pdfContext.setFillColor((configuration.redactionColor as! NSColor).cgColor)
                        pdfContext.fill(box)
                        
                        // Draw token text
                        drawToken(hit.token, in: box, context: pdfContext)
                    }
                }
                
                pdfContext.endPDFPage()
            }
            
            pdfContext.closePDF()
        #endif
    }

    private func drawToken(_ token: String, in box: CGRect, context: CGContext) {
        let fontSize = configuration.tokenFontSize ?? max(8, box.height * 0.5)
        let font = PlatformFont.systemFont(ofSize: fontSize)

        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .center

        #if canImport(UIKit)
            let attributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: configuration.tokenColor as! UIColor,
                .paragraphStyle: paragraphStyle,
            ]
        #elseif canImport(AppKit)
            let attributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: configuration.tokenColor as! NSColor,
                .paragraphStyle: paragraphStyle,
            ]
        #endif

        let insetBox = box.insetBy(dx: 2, dy: 2)
        token.draw(in: insetBox, withAttributes: attributes)
    }
}
