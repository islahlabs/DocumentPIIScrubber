//
//  PIIAnalyticsView.swift
//  DocumentPIIScrubberDemo
//
//  Created by Riyad Shauk on 9/12/25.
//

import SwiftUI
import DocumentPIIScrubber

struct PIIAnalyticsView: View {
    let piiExport: PIIExport
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Summary Section
                    SummarySection(statistics: piiExport.statistics)
                    
                    // Category Breakdown
                    CategoryBreakdownSection(statistics: piiExport.statistics)
                    
                    // Detailed PII List
                    DetailedPIISection(mappings: piiExport.mappings)
                    
                    // Export Options
                    ExportSection(piiExport: piiExport)
                }
                .padding()
            }
            .navigationTitle("PII Analytics")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - Summary Section

struct SummarySection: View {
    let statistics: ExportStatistics
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Summary")
                .font(.headline)
            
            HStack(spacing: 20) {
                StatCard(
                    title: "Total PII Items",
                    value: "\(statistics.totalPIICount)",
                    icon: "person.2.fill",
                    color: .blue
                )
                
                StatCard(
                    title: "Unique Values",
                    value: "\(statistics.uniqueOriginalValues)",
                    icon: "star.fill",
                    color: .green
                )
                
                StatCard(
                    title: "Avg Confidence",
                    value: "\(Int(statistics.averageConfidence * 100))%",
                    icon: "checkmark.circle.fill",
                    color: .orange
                )
            }
        }
        .padding()
        .background(Color.gray.opacity(0.1))
        .cornerRadius(12)
    }
}

struct StatCard: View {
    let title: String
    let value: String
    let icon: String
    let color: Color
    
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundColor(color)
            
            Text(value)
                .font(.title2)
                .fontWeight(.bold)
            
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Category Breakdown

struct CategoryBreakdownSection: View {
    let statistics: ExportStatistics
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Categories")
                .font(.headline)
            
            LazyVStack(spacing: 8) {
                ForEach(Array(statistics.categoryCounts.keys.sorted()), id: \.self) { category in
                    CategoryRow(
                        category: category,
                        count: statistics.categoryCounts[category] ?? 0,
                        total: statistics.totalPIICount
                    )
                }
            }
        }
        .padding()
        .background(Color.gray.opacity(0.1))
        .cornerRadius(12)
    }
}

struct CategoryRow: View {
    let category: String
    let count: Int
    let total: Int
    
    private var percentage: Double {
        total > 0 ? Double(count) / Double(total) : 0
    }
    
    var body: some View {
        HStack {
            Text(category)
                .font(.subheadline)
                .fontWeight(.medium)
            
            Spacer()
            
            Text("\(count)")
                .font(.subheadline)
                .foregroundColor(.secondary)
            
            // Progress bar
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Rectangle()
                        .fill(Color.gray.opacity(0.3))
                        .frame(height: 4)
                        .cornerRadius(2)
                    
                    Rectangle()
                        .fill(categoryColor(for: category))
                        .frame(width: geometry.size.width * percentage, height: 4)
                        .cornerRadius(2)
                }
            }
            .frame(width: 60, height: 4)
        }
    }
    
    private func categoryColor(for category: String) -> Color {
        switch category.uppercased() {
        case "NAME":
            return .blue
        case "EMAIL":
            return .green
        case "PHONE":
            return .orange
        case "ADDRESS":
            return .purple
        case "ORGANIZATION":
            return .red
        case "USER":
            return .indigo
        default:
            return .gray
        }
    }
}

// MARK: - Detailed PII Section

struct DetailedPIISection: View {
    let mappings: [PIIMapping]
    @State private var searchText = ""
    @State private var selectedCategory = "All"
    
    private var filteredMappings: [PIIMapping] {
        var filtered = mappings
        
        // Filter by search text
        if !searchText.isEmpty {
            filtered = filtered.filter { mapping in
                mapping.original.localizedCaseInsensitiveContains(searchText) ||
                mapping.category.localizedCaseInsensitiveContains(searchText)
            }
        }
        
        // Filter by category
        if selectedCategory != "All" {
            filtered = filtered.filter { $0.category == selectedCategory }
        }
        
        return filtered
    }
    
    private var categories: [String] {
        let allCategories = Set(mappings.map { $0.category })
        return ["All"] + Array(allCategories).sorted()
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Detected PII")
                .font(.headline)
            
            // Search and filter controls
            VStack(spacing: 8) {
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.secondary)
                    TextField("Search PII...", text: $searchText)
                }
                .padding(8)
                .background(Color.gray.opacity(0.1))
                .cornerRadius(8)
                
                Picker("Category", selection: $selectedCategory) {
                    ForEach(categories, id: \.self) { category in
                        Text(category).tag(category)
                    }
                }
                .pickerStyle(SegmentedPickerStyle())
            }
            
            // PII List
            LazyVStack(spacing: 8) {
                ForEach(filteredMappings, id: \.token) { mapping in
                    PIIMappingRow(mapping: mapping)
                }
            }
        }
        .padding()
        .background(Color.gray.opacity(0.1))
        .cornerRadius(12)
    }
}

struct PIIMappingRow: View {
    let mapping: PIIMapping
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(mapping.original)
                    .font(.subheadline)
                    .fontWeight(.medium)
                
                Spacer()
                
                Text(mapping.category)
                    .font(.caption)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(categoryColor(for: mapping.category))
                    .foregroundColor(.white)
                    .cornerRadius(4)
            }
            
            HStack {
                Text("Token: \(mapping.token)")
                    .font(.caption)
                    .foregroundColor(.secondary)
                
                Spacer()
                
                Text("\(Int(mapping.confidence * 100))% confidence")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding(8)
        .background(Color.white)
        .cornerRadius(8)
    }
    
    private func categoryColor(for category: String) -> Color {
        switch category.uppercased() {
        case "NAME":
            return .blue
        case "EMAIL":
            return .green
        case "PHONE":
            return .orange
        case "ADDRESS":
            return .purple
        case "ORGANIZATION":
            return .red
        case "USER":
            return .indigo
        default:
            return .gray
        }
    }
}

// MARK: - Export Section

struct ExportSection: View {
    let piiExport: PIIExport
    @State private var showingShareSheet = false
    @State private var exportData: Data?
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Export Data")
                .font(.headline)
            
            HStack(spacing: 12) {
                Button("Export as JSON") {
                    exportAsJSON()
                }
                .buttonStyle(ExportButtonStyle())
                
                Button("Export as PLIST") {
                    exportAsPLIST()
                }
                .buttonStyle(ExportButtonStyle())
            }
        }
        .padding()
        .background(Color.gray.opacity(0.1))
        .cornerRadius(12)
        .sheet(isPresented: $showingShareSheet) {
            if let data = exportData {
                ShareSheet(activityItems: [data])
            }
        }
    }
    
    private func exportAsJSON() {
        do {
            let scrubber = DocumentPIIScrubber()
            exportData = try scrubber.exportAsJSON()
            showingShareSheet = true
        } catch {
            // Handle error
        }
    }
    
    private func exportAsPLIST() {
        do {
            let scrubber = DocumentPIIScrubber()
            exportData = try scrubber.exportAsPropertyList()
            showingShareSheet = true
        } catch {
            // Handle error
        }
    }
}

struct ExportButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline)
            .foregroundColor(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Color.blue)
            .cornerRadius(8)
            .scaleEffect(configuration.isPressed ? 0.95 : 1.0)
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let activityItems: [Any]
    
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }
    
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: - Preview

#Preview {
    PIIAnalyticsView(piiExport: PIIExport(
        mappings: [],
        documentMetadata: DocumentMetadata(
            fileName: "sample.pdf",
            pageCount: 1,
            processedDate: Date(),
            fileSize: 1024
        ),
        configuration: ExportableConfiguration(
            tokenPrefix: "PII",
            includeStyleInTokens: true,
            dpi: 144
        ),
        statistics: ExportStatistics(
            totalPIICount: 5,
            categoryCounts: ["NAME": 2, "EMAIL": 2, "PHONE": 1],
            uniqueOriginalValues: 4,
            averageConfidence: 0.85,
            detectionMethodCounts: ["NSDataDetector": 3, "NaturalLanguage": 2]
        )
    ))
}
