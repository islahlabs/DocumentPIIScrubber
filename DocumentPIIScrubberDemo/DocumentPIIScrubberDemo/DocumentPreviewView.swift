//
//  DocumentPreviewView.swift
//  DocumentPIIScrubberDemo
//
//  Created by Riyad Shauk on 9/12/25.
//

import SwiftUI
import PDFKit
import WebKit

struct DocumentPreviewView: View {
    let documentURL: URL?
    let isScrubbed: Bool
    
    var body: some View {
        Group {
            if let url = documentURL {
                switch url.pathExtension.lowercased() {
                case "pdf":
                    PDFPreviewView(documentURL: url, isScrubbed: isScrubbed)
                case "docx":
                    DOCXPreviewView(documentURL: url, isScrubbed: isScrubbed)
                default:
                    UnsupportedFormatView()
                }
            } else {
                EmptyPreviewView()
            }
        }
    }
}

// MARK: - PDF Preview

struct PDFPreviewView: View {
    let documentURL: URL
    let isScrubbed: Bool
    
    var body: some View {
        PDFViewRepresentable(documentURL: documentURL)
            .overlay(
                // Add a subtle overlay to indicate scrubbed status
                isScrubbed ? 
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.red, lineWidth: 2)
                    .background(Color.red.opacity(0.1))
                : nil
            )
    }
}

struct PDFViewRepresentable: UIViewRepresentable {
    let documentURL: URL
    
    func makeUIView(context: Context) -> PDFView {
        let pdfView = PDFView()
        pdfView.autoScales = true
        pdfView.displayMode = .singlePageContinuous
        pdfView.displayDirection = .vertical
        pdfView.backgroundColor = UIColor.systemBackground
        
        if let document = PDFDocument(url: documentURL) {
            pdfView.document = document
        }
        
        return pdfView
    }
    
    func updateUIView(_ pdfView: PDFView, context: Context) {
        // No updates needed
    }
}

// MARK: - DOCX Preview

struct DOCXPreviewView: View {
    let documentURL: URL
    let isScrubbed: Bool
    
    var body: some View {
        WebViewRepresentable(documentURL: documentURL)
            .overlay(
                // Add a subtle overlay to indicate scrubbed status
                isScrubbed ? 
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.red, lineWidth: 2)
                    .background(Color.red.opacity(0.1))
                : nil
            )
    }
}

struct WebViewRepresentable: UIViewRepresentable {
    let documentURL: URL
    
    func makeUIView(context: Context) -> WKWebView {
        let webView = WKWebView()
        webView.backgroundColor = UIColor.systemBackground
        
        // Load the DOCX file
        webView.loadFileURL(documentURL, allowingReadAccessTo: documentURL.deletingLastPathComponent())
        
        return webView
    }
    
    func updateUIView(_ webView: WKWebView, context: Context) {
        // No updates needed
    }
}

// MARK: - Empty and Unsupported Views

struct EmptyPreviewView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "doc")
                .font(.system(size: 40))
                .foregroundColor(.gray)
            
            Text("No Document Selected")
                .font(.headline)
                .foregroundColor(.secondary)
            
            Text("Tap 'Select Document' to choose a PDF or DOCX file")
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.gray.opacity(0.1))
    }
}

struct UnsupportedFormatView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 40))
                .foregroundColor(.orange)
            
            Text("Unsupported Format")
                .font(.headline)
                .foregroundColor(.secondary)
            
            Text("This file format is not supported for preview")
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.gray.opacity(0.1))
    }
}

// MARK: - Preview

#Preview("Empty") {
    DocumentPreviewView(documentURL: nil, isScrubbed: false)
        .frame(height: 300)
}

#Preview("PDF") {
    DocumentPreviewView(documentURL: URL(fileURLWithPath: "/path/to/sample.pdf"), isScrubbed: false)
        .frame(height: 300)
}
