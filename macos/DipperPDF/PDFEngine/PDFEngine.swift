import AppKit
import PDFKit
import Quartz
import CoreText

/// PDFKit objects never cross this actor boundary. Callers exchange immutable data.
actor PDFEngine {
    static let shared = PDFEngine()
    typealias Progress = @Sendable (Double) async -> Void

    func load(_ url: URL) throws -> PDFFile {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let data: Data
        do { data = try Data(contentsOf: url) } catch { throw PDFError.permission }
        return try snapshot(data, url: url)
    }

    func snapshot(_ data: Data, url: URL, sources: [URL] = []) throws -> PDFFile {
        let doc = try document(data)
        return PDFFile(originalURLs: sources, url: url, data: data, pageCount: doc.pageCount)
    }

    private func document(_ data: Data) throws -> PDFDocument {
        try Task.checkCancellation()
        guard let doc = PDFDocument(data: data) else { throw PDFError.invalid }
        guard !doc.isEncrypted else { throw PDFError.encrypted }
        guard doc.pageCount > 0 else { throw PDFError.invalid }
        for index in 0..<doc.pageCount {
            try Task.checkCancellation()
            guard doc.page(at: index)?.pageRef != nil else { throw PDFError.invalid }
        }
        return doc
    }

    /// Only Unlock accepts encrypted inputs. Locked documents have no readable page count yet.
    func loadForUnlock(_ url: URL) throws -> PDFFile {
        try Task.checkCancellation()
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let data: Data
        do { data = try Data(contentsOf: url) } catch { throw PDFError.permission }
        try Task.checkCancellation()
        guard let input = PDFDocument(data: data) else { throw PDFError.invalid }
        guard input.isEncrypted else { throw PDFError.notEncrypted }
        return PDFFile(url: url, data: data, pageCount: input.isLocked ? 0 : input.pageCount)
    }

    func unlock(_ file: PDFFile, password: String, progress: Progress) async throws -> PDFResult {
        try Task.checkCancellation()
        guard let input = PDFDocument(data: file.data) else { throw PDFError.invalid }
        guard input.isEncrypted else { throw PDFError.notEncrypted }
        guard input.unlock(withPassword: password), !input.isLocked else { throw PDFError.incorrectPassword }
        // Already-open encrypted PDFs can report successful unlocking for an incorrect password.
        // Check the actual permissions, including upgrades obtained with the owner password.
        guard input.permissionsStatus == .owner || (input.allowsCopying && input.allowsDocumentAssembly) else {
            throw PDFError.restrictedPDF
        }
        guard input.pageCount > 0 else { throw PDFError.invalid }
        let output = PDFDocument()
        output.documentAttributes = input.documentAttributes
        for index in 0..<input.pageCount {
            try Task.checkCancellation()
            guard let original = input.page(at: index), original.pageRef != nil,
                  let page = original.copy() as? PDFPage else { throw PDFError.processing }
            output.insert(page, at: output.pageCount)
            await progress(Double(index + 1) / Double(input.pageCount))
        }
        // A fresh document carries no encryption settings. result() reopens the bytes and
        // explicitly rejects encryption, including encryption with an empty user password.
        return try result(output, name: file.url.deletingPathExtension().lastPathComponent + "-unlocked.pdf")
    }

    func metadata(_ file: PDFFile) throws -> PDFMetadata {
        let attributes = try document(file.data).documentAttributes ?? [:]
        return PDFMetadata(title: attributes[PDFDocumentAttribute.titleAttribute] as? String ?? "",
                           author: attributes[PDFDocumentAttribute.authorAttribute] as? String ?? "",
                           subject: attributes[PDFDocumentAttribute.subjectAttribute] as? String ?? "",
                           keywords: attributes[PDFDocumentAttribute.keywordsAttribute] as? [String] ?? [])
    }

    func editMetadata(_ file: PDFFile, metadata: PDFMetadata, progress: Progress) async throws -> PDFResult {
        let doc = try document(file.data)
        var attributes = doc.documentAttributes ?? [:]
        // Retain attributes outside the four editable fields, including creation metadata.
        for (key, value) in [(PDFDocumentAttribute.titleAttribute, metadata.title),
                             (.authorAttribute, metadata.author), (.subjectAttribute, metadata.subject)] {
            if value.isEmpty { attributes.removeValue(forKey: key) }
            else { attributes[key] = value }
        }
        if metadata.keywords.isEmpty { attributes.removeValue(forKey: PDFDocumentAttribute.keywordsAttribute) }
        else { attributes[PDFDocumentAttribute.keywordsAttribute] = metadata.keywords }
        doc.documentAttributes = attributes
        await progress(0.5)
        let output = try result(doc, name: file.url.deletingPathExtension().lastPathComponent + "-metadata.pdf")
        await progress(1)
        try Task.checkCancellation()
        return output
    }

    /// Rebuild exclusively from sanitized pixels. Original PDF objects, text streams,
    /// attachments, annotations and attributes never enter the output context.
    func redact(_ file: PDFFile, settings: RedactionSettings, progress: Progress) async throws -> RedactionResult {
        let input = try document(file.data)
        guard settings.isValid(pageCount: input.pageCount) else { throw PDFError.redactionSettings }
        var regions = [[CGRect]](repeating: [], count: input.pageCount)
        var matchCount = 0
        for index in (settings.firstPage - 1)..<settings.lastPage {
            try Task.checkCancellation()
            guard let page = input.page(at: index) else { throw PDFError.processing }
            let text = page.string ?? ""
            for range in try settings.matches(in: text) {
                try Task.checkCancellation()
                // PDFKit raises an Objective-C exception for an out-of-bounds selection.
                guard range.length > 0, NSMaxRange(range) <= page.numberOfCharacters,
                      let selection = page.selection(for: range) else { throw PDFError.processing }
                let lines = selection.selectionsByLine()
                guard !lines.isEmpty else { throw PDFError.processing }
                var visible = false
                for line in lines {
                    let bounds = line.bounds(for: page)
                    guard !bounds.isEmpty, !bounds.isNull,
                          [bounds.minX, bounds.minY, bounds.maxX, bounds.maxY].allSatisfy(\.isFinite) else {
                        throw PDFError.processing
                    }
                    // Include glyph overhang and anti-aliased edge pixels, even if that
                    // covers a little neighboring text. Never shrink to text ink bounds.
                    let covered = bounds.insetBy(dx: -2, dy: -2)
                        .intersection(page.bounds(for: .cropBox))
                    if !covered.isNull, !covered.isEmpty {
                        regions[index].append(covered)
                        visible = true
                    }
                }
                if visible { matchCount += 1 }
            }
            await progress(0.3 * Double(index - settings.firstPage + 2) / Double(settings.lastPage - settings.firstPage + 1))
        }
        guard matchCount > 0 else { throw PDFError.noRedactionMatches }
        let bytes = NSMutableData()
        guard let consumer = CGDataConsumer(data: bytes) else { throw PDFError.processing }
        var defaultBounds = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let output = CGContext(consumer: consumer, mediaBox: &defaultBounds, nil) else { throw PDFError.processing }
        for index in 0..<input.pageCount {
            try Task.checkCancellation()
            try autoreleasepool {
                guard let page = input.page(at: index), let reference = page.pageRef else { throw PDFError.processing }
                let crop = reference.getBoxRect(.cropBox).intersection(reference.getBoxRect(.mediaBox))
                let rotation = (page.rotation % 360 + 360) % 360
                guard [0, 90, 180, 270].contains(rotation), !crop.isNull, !crop.isEmpty else { throw PDFError.processing }
                let size = rotation == 90 || rotation == 270 ? CGSize(width: crop.height, height: crop.width) : crop.size
                // Two pixels per point = 144 dpi. Bound allocations before converting to Int.
                let pixelWidth = ceil(size.width * 2), pixelHeight = ceil(size.height * 2)
                guard pixelWidth.isFinite, pixelHeight.isFinite, pixelWidth > 0, pixelHeight > 0,
                      pixelWidth <= 20_000, pixelHeight <= 20_000,
                      pixelWidth * pixelHeight <= 40_000_000 else { throw PDFError.redactionPageSize }
                let width = Int(pixelWidth), height = Int(pixelHeight)
                guard let bitmap = CGContext(data: nil, width: width, height: height,
                    bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { throw PDFError.processing }
                let pixels = CGRect(x: 0, y: 0, width: width, height: height)
                bitmap.setFillColor(CGColor(gray: 1, alpha: 1))
                bitmap.fill(pixels)
                // Quartz's fit transform does not upscale. Map to page points first,
                // then explicitly scale to the 144 dpi bitmap.
                let displayed = CGRect(origin: .zero, size: size)
                let transform = reference.getDrawingTransform(.cropBox, rect: displayed, rotate: 0, preserveAspectRatio: true)
                    .concatenating(CGAffineTransform(scaleX: pixelWidth / size.width, y: pixelHeight / size.height))
                bitmap.saveGState()
                bitmap.concatenate(transform)
                bitmap.drawPDFPage(reference)
                bitmap.restoreGState()
                try Task.checkCancellation()
                bitmap.setBlendMode(.copy)
                bitmap.setShouldAntialias(false)
                bitmap.setFillColor(CGColor(gray: 0, alpha: 1))
                for region in regions[index] {
                    // Round outward in device pixels. Fill the bitmap before making the
                    // only image embedded in the fresh PDF, never overlay original content.
                    bitmap.fill(region.applying(transform).integral.intersection(pixels))
                }
                guard let sanitized = bitmap.makeImage() else { throw PDFError.processing }
                var pageBounds = CGRect(origin: .zero, size: size)
                let boxData = Data(bytes: &pageBounds, count: MemoryLayout<CGRect>.size)
                output.beginPDFPage([kCGPDFContextMediaBox as String: boxData] as CFDictionary)
                output.draw(sanitized, in: pageBounds)
                output.endPDFPage()
            }
            await progress(0.3 + 0.7 * Double(index + 1) / Double(input.pageCount))
        }
        output.closePDF()
        try Task.checkCancellation()
        let data = bytes as Data
        let validated = try document(data)
        guard validated.pageCount == input.pageCount else { throw PDFError.processing }
        for index in 0..<validated.pageCount {
            try Task.checkCancellation()
            guard let page = validated.page(at: index), (page.string ?? "").isEmpty,
                  page.annotations.isEmpty else { throw PDFError.processing }
        }
        return RedactionResult(pdf: PDFResult(data: data,
            suggestedName: file.url.deletingPathExtension().lastPathComponent + "-redacted.pdf"), matchCount: matchCount)
    }

    func compress(_ file: PDFFile, level: CompressionLevel, progress: Progress) async throws -> PDFResult {
        let doc = try document(file.data)
        await progress(0.1)
        // These settings mirror Apple's installed Reduce File Size Quartz filter.
        let properties: [String: Any] = [
            "Domains": ["Applications": true], "FilterType": 1, "Name": "DipperPDF \(level.rawValue)",
            "FilterData": ["ColorSettings": ["ImageSettings": [
                "Compression Quality": level.quality, "ImageCompression": "ImageJPEGCompress",
                "ImageScaleSettings": ["ImageResolution": level.dpi, "ImageScaleInterpolate": true,
                                       "ImageSizeMax": level.dpi * 20, "ImageSizeMin": 0]
            ]]]
        ]
        guard let filter = QuartzFilter(properties: properties),
              let output = doc.dataRepresentation(options: [PDFDocumentWriteOption(rawValue: "QuartzFilter"): filter]) else {
            throw PDFError.processing
        }
        try Task.checkCancellation()
        let validated = try document(output)
        guard validated.pageCount == file.pageCount else { throw PDFError.processing }
        await progress(1)
        try Task.checkCancellation()
        // Never offer a larger file when the source is already optimized.
        return PDFResult(data: output.count < file.data.count ? output : file.data,
                         suggestedName: file.url.deletingPathExtension().lastPathComponent + "-compressed.pdf")
    }

    func merge(_ files: [PDFFile], progress: Progress) async throws -> PDFResult {
        guard files.count >= 2 else { throw PDFError.processing }
        let output = PDFDocument()
        let total = files.reduce(0) { $0 + $1.pageCount }
        for file in files {
            let input = try document(file.data)
            for index in 0..<input.pageCount {
                try Task.checkCancellation()
                guard let page = input.page(at: index)?.copy() as? PDFPage else { throw PDFError.processing }
                output.insert(page, at: output.pageCount)
                await progress(Double(output.pageCount) / Double(total))
            }
        }
        return try result(output, name: "Merged.pdf")
    }

    func rotate(_ file: PDFFile, rotations: [Int: Int], progress: Progress) async throws -> PDFResult {
        let doc = try document(file.data)
        for index in 0..<doc.pageCount {
            try Task.checkCancellation()
            guard let page = doc.page(at: index) else { throw PDFError.processing }
            page.rotation = ((page.rotation + rotations[index, default: 0]) % 360 + 360) % 360
            await progress(Double(index + 1) / Double(doc.pageCount))
        }
        return try result(doc, name: file.url.deletingPathExtension().lastPathComponent + "-rotated.pdf")
    }

    /// Margins refer to the visible edges after page rotation, relative to the current crop box.
    func crop(_ file: PDFFile, settings: CropSettings, progress: Progress) async throws -> PDFResult {
        let doc = try document(file.data)
        guard settings.isValid(pageCount: doc.pageCount) else { throw PDFError.croppingSettings }
        for index in (settings.firstPage - 1)..<settings.lastPage {
            try Task.checkCancellation()
            guard let page = doc.page(at: index) else { throw PDFError.processing }
            let bounds = page.bounds(for: .cropBox)
            let rotation = (page.rotation % 360 + 360) % 360
            let insets: (left: Double, bottom: Double, right: Double, top: Double)
            switch rotation {
            case 0: insets = (settings.left, settings.bottom, settings.right, settings.top)
            case 90: insets = (settings.top, settings.left, settings.bottom, settings.right)
            case 180: insets = (settings.right, settings.top, settings.left, settings.bottom)
            case 270: insets = (settings.bottom, settings.right, settings.top, settings.left)
            default: throw PDFError.croppingSettings
            }
            let width = bounds.width - insets.left - insets.right
            let height = bounds.height - insets.bottom - insets.top
            // CGRect reports standardized dimensions even for negative sizes.
            // Validate the raw dimensions before constructing the crop rectangle.
            guard width.isFinite, height.isFinite, width > 0, height > 0 else { throw PDFError.croppingSettings }
            let cropped = CGRect(x: bounds.minX + insets.left, y: bounds.minY + insets.bottom,
                                 width: width, height: height)
            guard cropped.minX.isFinite, cropped.minY.isFinite else { throw PDFError.croppingSettings }
            page.setBounds(cropped, for: .cropBox)
            await progress(Double(index - settings.firstPage + 2) / Double(settings.lastPage - settings.firstPage + 1))
        }
        return try result(doc, name: file.url.deletingPathExtension().lastPathComponent + "-cropped.pdf")
    }

    func addPageNumbers(_ file: PDFFile, settings: PageNumberSettings, progress: Progress) async throws -> PDFResult {
        let doc = try document(file.data)
        guard settings.isValid(pageCount: doc.pageCount) else { throw PDFError.numberingSettings }
        let count = settings.lastPage - settings.firstPage + 1
        for index in (settings.firstPage - 1)..<settings.lastPage {
            try Task.checkCancellation()
            guard let page = doc.page(at: index), let reference = page.pageRef else { throw PDFError.processing }
            let crop = reference.getBoxRect(.cropBox)
            let rotated = ((page.rotation % 360) + 360) % 360
            let size = rotated == 90 || rotated == 270 ? CGSize(width: crop.height, height: crop.width) : crop.size
            let displayed = CGRect(origin: .zero, size: size)
            let transform = reference.getDrawingTransform(.cropBox, rect: displayed, rotate: 0, preserveAspectRatio: true)
            let label = String(settings.startingNumber + (index - (settings.firstPage - 1)))
            let layout = PageNumberLayout(label: label, settings: settings, displayed: displayed)
            guard displayed.insetBy(dx: 8, dy: 8).contains(layout.labelBounds) else {
                throw PDFError.numberingSettings
            }
            let data = NSMutableData()
            var media = reference.getBoxRect(.mediaBox)
            guard let consumer = CGDataConsumer(data: data),
                  let context = CGContext(consumer: consumer, mediaBox: &media, nil) else { throw PDFError.processing }
            context.beginPDFPage(nil)
            context.drawPDFPage(reference)
            context.saveGState()
            context.concatenate(transform.inverted())
            context.textMatrix = .identity
            context.textPosition = CGPoint(x: layout.labelBounds.minX, y: layout.labelBounds.minY + 4)
            CTLineDraw(layout.line, context)
            context.restoreGState()
            context.endPDFPage()
            context.closePDF()
            guard let numbered = PDFDocument(data: data as Data)?.page(at: 0) else { throw PDFError.processing }
            try replacePage(in: doc, at: index, with: numbered, preserving: page)
            await progress(Double(index - settings.firstPage + 2) / Double(count))
        }
        return try result(doc, name: file.url.deletingPathExtension().lastPathComponent + "-numbered.pdf")
    }

    func addWatermark(_ file: PDFFile, settings: WatermarkSettings, progress: Progress) async throws -> PDFResult {
        let doc = try document(file.data)
        guard settings.isValid(pageCount: doc.pageCount) else { throw PDFError.watermarkSettings }
        let count = settings.lastPage - settings.firstPage + 1
        for index in (settings.firstPage - 1)..<settings.lastPage {
            try Task.checkCancellation()
            guard let page = doc.page(at: index), let reference = page.pageRef else { throw PDFError.processing }
            let crop = reference.getBoxRect(.cropBox)
            let rotated = ((page.rotation % 360) + 360) % 360
            let size = rotated == 90 || rotated == 270 ? CGSize(width: crop.height, height: crop.width) : crop.size
            let displayed = CGRect(origin: .zero, size: size)
            let layout = try WatermarkLayout(settings: settings, displayed: displayed)
            let transform = reference.getDrawingTransform(.cropBox, rect: displayed, rotate: 0, preserveAspectRatio: true)
            let data = NSMutableData()
            var media = reference.getBoxRect(.mediaBox)
            guard let consumer = CGDataConsumer(data: data),
                  let context = CGContext(consumer: consumer, mediaBox: &media, nil) else { throw PDFError.processing }
            context.beginPDFPage(nil)
            context.drawPDFPage(reference)
            context.saveGState()
            // Draw in upright visible coordinates, then map back to the original page.
            context.concatenate(transform.inverted())
            context.clip(to: displayed)
            context.translateBy(x: layout.center.x, y: layout.center.y)
            context.rotate(by: layout.radians)
            context.scaleBy(x: layout.scale, y: layout.scale)
            context.setAlpha(CGFloat(settings.opacity))
            context.textMatrix = .identity
            context.textPosition = CGPoint(x: -layout.textBounds.midX, y: -layout.textBounds.midY)
            CTLineDraw(layout.line, context)
            context.restoreGState()
            context.endPDFPage()
            context.closePDF()
            guard let stamped = PDFDocument(data: data as Data)?.page(at: 0) else { throw PDFError.processing }
            try replacePage(in: doc, at: index, with: stamped, preserving: page)
            await progress(Double(index - settings.firstPage + 2) / Double(count))
        }
        return try result(doc, name: file.url.deletingPathExtension().lastPathComponent + "-watermarked.pdf")
    }

    func removePages(_ file: PDFFile, removing indices: Set<Int>, progress: Progress) async throws -> PDFResult {
        let input = try document(file.data)
        guard !indices.isEmpty, indices.count < input.pageCount,
              indices.allSatisfy({ (0..<input.pageCount).contains($0) }) else {
            throw PDFError.pageSelection
        }
        let output = PDFDocument()
        for index in 0..<input.pageCount {
            try Task.checkCancellation()
            if !indices.contains(index) {
                guard let page = input.page(at: index)?.copy() as? PDFPage else { throw PDFError.processing }
                output.insert(page, at: output.pageCount)
            }
            await progress(Double(index + 1) / Double(input.pageCount))
        }
        return try result(output, name: file.url.deletingPathExtension().lastPathComponent + "-removed.pdf")
    }

    func extractPages(_ file: PDFFile, selecting indices: Set<Int>, progress: Progress) async throws -> PDFResult {
        let input = try document(file.data)
        guard !indices.isEmpty, indices.allSatisfy({ (0..<input.pageCount).contains($0) }) else {
            throw PDFError.extractionSelection
        }
        let output = PDFDocument()
        // Selection order never changes the original page order.
        for index in indices.sorted() {
            try Task.checkCancellation()
            guard let page = input.page(at: index)?.copy() as? PDFPage else { throw PDFError.processing }
            output.insert(page, at: output.pageCount)
            await progress(Double(output.pageCount) / Double(indices.count))
        }
        return try result(output, name: file.url.deletingPathExtension().lastPathComponent + "-extracted.pdf")
    }

    func removeAnnotations(_ file: PDFFile, progress: Progress) async throws -> PDFResult {
        let doc = try document(file.data)
        // Remove review markup only; preserve links, widgets, and unfamiliar subtypes.
        let removable: Set<String> = ["Text", "FreeText", "Line", "Square", "Circle",
                                      "Polygon", "PolyLine", "Highlight", "Underline", "StrikeOut",
                                      "Squiggly", "Stamp", "Caret", "Ink", "Popup"]
        var changed = false
        for index in 0..<doc.pageCount {
            try Task.checkCancellation()
            guard let page = doc.page(at: index) else { throw PDFError.processing }
            for annotation in page.annotations {
                try Task.checkCancellation()
                if let type = annotation.type, removable.contains(type.trimmingCharacters(in: CharacterSet(charactersIn: "/"))) {
                    page.removeAnnotation(annotation)
                    changed = true
                }
            }
            await progress(Double(index + 1) / Double(doc.pageCount))
        }
        try Task.checkCancellation()
        let name = file.url.deletingPathExtension().lastPathComponent + "-without-annotations.pdf"
        // Avoid rewriting a document that has no removable markup.
        return changed ? try result(doc, name: name) : PDFResult(data: file.data, suggestedName: name)
    }

    /// Compare selectable text by page number; render a searchable, separate report.
    func compareText(_ original: PDFFile, revised: PDFFile, progress: Progress) async throws -> PDFComparison {
        let before = try document(original.data), after = try document(revised.data)
        let count = max(before.pageCount, after.pageCount)
        let report = NSMutableAttributedString(string: "")
        let font = CTFontCreateWithName("Helvetica" as CFString, 11, nil)
        func append(_ text: String, color: CGColor = CGColor(gray: 0.1, alpha: 1)) {
            report.append(NSAttributedString(string: text + "\n", attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): color
            ]))
        }
        append("Compare PDF — selectable text")
        append("Original: \(original.name) (\(before.pageCount) pages)")
        append("Revised: \(revised.name) (\(after.pageCount) pages)")
        append("Pages paired by number. − Removed / + Added / = Unchanged.")
        append("Images, formatting, and metadata are not compared. Missing text needs review.\n")
        var changed: [Int] = [], withoutText: [Int] = []
        var additions = 0, removals = 0
        for index in 0..<count {
            try Task.checkCancellation()
            let oldPage = before.page(at: index), newPage = after.page(at: index)
            let oldText = (oldPage?.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let newText = (newPage?.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            append("Page \(index + 1)")
            if oldPage == nil { append("Original page missing; revised page added.") }
            if newPage == nil { append("Revised page missing; original page removed.") }
            if oldPage != nil && oldText.isEmpty || newPage != nil && newText.isEmpty {
                withoutText.append(index + 1)
                append("Review needed: \(oldPage != nil && oldText.isEmpty ? "original" : "revised") page has no selectable text.")
                if oldPage != nil && oldText.isEmpty && newPage != nil && newText.isEmpty {
                    append("Both pages have no selectable text; equality cannot be determined.")
                }
            }
            let oldLines = oldText.isEmpty ? [] : oldText.components(separatedBy: .newlines)
            let newLines = newText.isEmpty ? [] : newText.components(separatedBy: .newlines)
            // Bound worst-case diff work for unusually dense pages, while remaining cancellable.
            guard oldLines.count <= 2000, newLines.count <= 2000,
                  oldText.utf16.count <= 200_000, newText.utf16.count <= 200_000 else {
                throw PDFComparisonError.densePage(index + 1)
            }
            var removed = Set<Int>(), added = Set<Int>()
            for change in newLines.difference(from: oldLines) {
                switch change {
                case .remove(let offset, _, _): removed.insert(offset)
                case .insert(let offset, _, _): added.insert(offset)
                }
            }
            try Task.checkCancellation()
            additions += added.count
            removals += removed.count
            if !removed.isEmpty || !added.isEmpty || oldPage == nil || newPage == nil {
                changed.append(index + 1)
            } else if !oldText.isEmpty {
                append("No selectable-text changes.")
            }
            var oldIndex = 0, newIndex = 0
            while oldIndex < oldLines.count || newIndex < newLines.count {
                try Task.checkCancellation()
                if removed.contains(oldIndex) {
                    append("− " + oldLines[oldIndex], color: CGColor(red: 0.65, green: 0.08, blue: 0.08, alpha: 1))
                    oldIndex += 1
                } else if added.contains(newIndex) {
                    append("+ " + newLines[newIndex], color: CGColor(red: 0.05, green: 0.4, blue: 0.15, alpha: 1))
                    newIndex += 1
                } else {
                    guard oldIndex < oldLines.count, newIndex < newLines.count else { throw PDFError.processing }
                    append("= " + oldLines[oldIndex])
                    oldIndex += 1
                    newIndex += 1
                }
            }
            append("")
            await progress(Double(index + 1) / Double(count) * 0.9)
        }
        append("Summary: \(changed.count) page pairs differ; \(additions) added lines; \(removals) removed lines.")
        append("\(withoutText.count) page pairs need review for missing selectable text.")
        let bytes = NSMutableData()
        var bounds = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let consumer = CGDataConsumer(data: bytes as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &bounds, nil) else { throw PDFError.processing }
        let framesetter = CTFramesetterCreateWithAttributedString(report)
        let path = CGPath(rect: bounds.insetBy(dx: 36, dy: 36), transform: nil)
        var offset = 0
        while offset < report.length {
            try Task.checkCancellation()
            let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: offset, length: 0), path, nil)
            let visible = CTFrameGetVisibleStringRange(frame)
            guard visible.length > 0 else { throw PDFError.processing }
            context.beginPDFPage(nil)
            context.textMatrix = .identity
            CTFrameDraw(frame, context)
            context.endPDFPage()
            offset += visible.length
            await progress(0.9 + 0.1 * Double(offset) / Double(report.length))
        }
        context.closePDF()
        try Task.checkCancellation()
        _ = try document(bytes as Data)
        return PDFComparison(result: PDFResult(data: bytes as Data,
            suggestedName: original.url.deletingPathExtension().lastPathComponent + "-comparison.pdf"),
            changedPages: changed, addedLines: additions, removedLines: removals, pagesWithoutText: withoutText)
    }

    func extractText(_ file: PDFFile, progress: Progress) async throws -> PDFResult {
        let input = try document(file.data)
        var pages: [String] = []
        for index in 0..<input.pageCount {
            try Task.checkCancellation()
            guard let page = input.page(at: index) else { throw PDFError.processing }
            pages.append((page.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
            await progress(Double(index + 1) / Double(input.pageCount))
        }
        try Task.checkCancellation()
        guard pages.contains(where: { !$0.isEmpty }) else { throw PDFError.noText }
        return PDFResult(data: Data((pages.joined(separator: "\n\n") + "\n").utf8),
                         suggestedName: file.url.deletingPathExtension().lastPathComponent + "-text.txt")
    }

    /// Rebuild the page tree and serialized structure using PDFKit's readable snapshot.
    /// This is a best-effort rewrite, not recovery of missing objects or page content.
    func repair(_ file: PDFFile, progress: Progress) async throws -> PDFResult {
        let input = try document(file.data)
        guard input.pageCount == file.pageCount else { throw PDFError.invalid }
        let output = PDFDocument()
        output.documentAttributes = input.documentAttributes
        for index in 0..<input.pageCount {
            try Task.checkCancellation()
            guard let page = input.page(at: index)?.copy() as? PDFPage else { throw PDFError.processing }
            output.insert(page, at: output.pageCount)
            await progress(Double(index + 1) / Double(input.pageCount) * 0.9)
        }
        let repaired = try result(output, name: file.url.deletingPathExtension().lastPathComponent + "-repaired.pdf")
        // Reopen the serialized bytes and reject a rewrite that dropped pages.
        guard try document(repaired.data).pageCount == input.pageCount else { throw PDFError.processing }
        await progress(1)
        try Task.checkCancellation()
        return repaired
    }

    func reversePages(_ file: PDFFile, progress: Progress) async throws -> PDFResult {
        let input = try document(file.data)
        let output = PDFDocument()
        for index in (0..<input.pageCount).reversed() {
            try Task.checkCancellation()
            guard let page = input.page(at: index)?.copy() as? PDFPage else { throw PDFError.processing }
            output.insert(page, at: output.pageCount)
            await progress(Double(output.pageCount) / Double(input.pageCount))
        }
        return try result(output, name: file.url.deletingPathExtension().lastPathComponent + "-reversed.pdf")
    }

    func split(_ file: PDFFile, pagesPerFile: Int, progress: Progress) async throws -> [PDFResult] {
        let input = try document(file.data)
        guard pagesPerFile > 0, pagesPerFile <= input.pageCount else { throw PDFError.splitCount }
        let base = file.url.deletingPathExtension().lastPathComponent
        var outputs: [PDFResult] = []
        for start in stride(from: 0, to: input.pageCount, by: pagesPerFile) {
            let output = PDFDocument()
            let end = min(start + pagesPerFile, input.pageCount)
            for index in start..<end {
                try Task.checkCancellation()
                guard let page = input.page(at: index)?.copy() as? PDFPage else { throw PDFError.processing }
                output.insert(page, at: output.pageCount)
                await progress(Double(index + 1) / Double(input.pageCount))
            }
            outputs.append(try result(output, name: "\(base)-pages-\(start + 1)-\(end).pdf"))
        }
        try Task.checkCancellation()
        return outputs
    }

    /// Stage the entire batch, then publish a new folder. Existing files are never replaced.
    func saveSplit(_ outputs: [PDFResult], in folder: URL, name: String, sources: [URL],
                   progress: Progress) async throws -> URL {
        try Task.checkCancellation()
        guard !outputs.isEmpty, !name.isEmpty, name != ".", name != "..", !name.contains("/"),
              Set(outputs.map(\.suggestedName)).count == outputs.count,
              outputs.allSatisfy({ !$0.suggestedName.isEmpty && $0.suggestedName != "." &&
                  $0.suggestedName != ".." && !$0.suggestedName.contains("/") }) else { throw PDFError.save }
        let access = folder.startAccessingSecurityScopedResource()
        defer { if access { folder.stopAccessingSecurityScopedResource() } }
        let manager = FileManager.default
        let staging = folder.appendingPathComponent(".dipper-split-" + UUID().uuidString, isDirectory: true)
        do { try manager.createDirectory(at: staging, withIntermediateDirectories: false) }
        catch { throw PDFError.save }
        defer { try? manager.removeItem(at: staging) }
        for (index, output) in outputs.enumerated() {
            try Task.checkCancellation()
            try save(output, to: staging.appendingPathComponent(output.suggestedName), sources: sources)
            await progress(Double(index + 1) / Double(outputs.count))
        }
        try Task.checkCancellation()
        var destination = folder.appendingPathComponent(name, isDirectory: true)
        var suffix = 2
        while manager.fileExists(atPath: destination.path) {
            try Task.checkCancellation()
            destination = folder.appendingPathComponent("\(name)-\(suffix)", isDirectory: true)
            suffix += 1
        }
        // moveItem fails if a destination appears after the existence check.
        do { try manager.moveItem(at: staging, to: destination) }
        catch { throw PDFError.save }
        return destination
    }

    /// Render only the requested page. PDFKit objects never cross the actor boundary.
    func preview(_ data: Data, page index: Int, width: Double = 560) throws -> PDFPreview {
        try Task.checkCancellation()
        let doc = try document(data)
        guard index >= 0, index < doc.pageCount, let page = doc.page(at: index) else {
            throw PDFError.processing
        }
        let png: Data? = autoreleasepool {
            guard let tiff = page.thumbnail(of: NSSize(width: width, height: width * 1.4), for: .cropBox).tiffRepresentation,
                  let bitmap = NSBitmapImageRep(data: tiff) else { return nil }
            return bitmap.representation(using: .png, properties: [:])
        }
        try Task.checkCancellation()
        guard let png else { throw PDFError.processing }
        let bounds = page.bounds(for: .cropBox)
        let size = page.rotation % 180 == 0 ? bounds.size : CGSize(width: bounds.height, height: bounds.width)
        return PDFPreview(pageSize: size, imageData: png, pageCount: doc.pageCount)
    }

    func thumbnails(_ file: PDFFile, receive: @Sendable (Int, Data) async -> Void) async throws {
        let doc = try document(file.data)
        for index in 0..<doc.pageCount {
            try Task.checkCancellation()
            let png: Data? = autoreleasepool {
                guard let page = doc.page(at: index),
                      let tiff = page.thumbnail(of: NSSize(width: 140, height: 180), for: .cropBox).tiffRepresentation,
                      let bitmap = NSBitmapImageRep(data: tiff) else { return nil }
                return bitmap.representation(using: .png, properties: [:])
            }
            guard let png else { throw PDFError.processing }
            await receive(index, png)
        }
    }

    private func result(_ doc: PDFDocument, name: String) throws -> PDFResult {
        try Task.checkCancellation()
        guard let data = doc.dataRepresentation() else { throw PDFError.processing }
        _ = try document(data)
        return PDFResult(data: data, suggestedName: name)
    }

    /// Quartz creates a new page with a default box layout; retain the original
    /// visible boxes and interactive annotations when publishing drawn content.
    private func replacePage(in document: PDFDocument, at index: Int, with rendered: PDFPage,
                             preserving original: PDFPage) throws {
        rendered.rotation = original.rotation
        for box in [PDFDisplayBox.cropBox, .bleedBox, .trimBox, .artBox] {
            rendered.setBounds(original.bounds(for: box), for: box)
        }
        for annotation in original.annotations {
            guard let copy = annotation.copy() as? PDFAnnotation else { throw PDFError.processing }
            rendered.addAnnotation(copy)
        }
        document.removePage(at: index)
        document.insert(rendered, at: index)
    }

    func save(_ result: PDFResult, to destination: URL, sources: [URL]) throws {
        try Task.checkCancellation()
        let access = destination.startAccessingSecurityScopedResource()
        defer { if access { destination.stopAccessingSecurityScopedResource() } }
        let target = destination.resolvingSymlinksInPath().standardizedFileURL
        let targetID = try? destination.resourceValues(forKeys: [.fileResourceIdentifierKey]).fileResourceIdentifier
        for source in sources {
            let original = source.resolvingSymlinksInPath().standardizedFileURL
            if target == original {
                throw PDFError.sourceOverwrite
            }
            if let targetID,
               let sourceID = try? source.resourceValues(forKeys: [.fileResourceIdentifierKey]).fileResourceIdentifier,
               (sourceID as AnyObject).isEqual(targetID) {
                throw PDFError.sourceOverwrite
            }
        }
        do { try result.data.write(to: destination, options: .atomic) } catch { throw PDFError.save }
    }
}

/// Text layout uses visible coordinates; the engine maps it back to the PDF page.
private struct PageNumberLayout {
    let labelBounds: CGRect
    let line: CTLine

    init(label: String, settings: PageNumberSettings, displayed: CGRect) {
        let text = NSAttributedString(string: label, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("Helvetica" as CFString, CGFloat(settings.fontSize), nil),
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0, alpha: 1)
        ])
        line = CTLineCreateWithAttributedString(text)
        let width = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        let x: CGFloat
        switch settings.position {
        case .left: x = 24
        case .center: x = (displayed.width - width) / 2
        case .right: x = displayed.width - 24 - width
        }
        labelBounds = CGRect(x: x, y: 24, width: width, height: CGFloat(settings.fontSize) + 8)
    }
}

/// Fit the rotated glyph bounds inside each visible page without clipping long labels.
private struct WatermarkLayout {
    let line: CTLine
    let textBounds: CGRect
    let radians: CGFloat
    let scale: CGFloat
    let center: CGPoint

    init(settings: WatermarkSettings, displayed: CGRect) throws {
        let text = NSAttributedString(string: settings.label, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("Helvetica-Bold" as CFString, CGFloat(settings.fontSize), nil),
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0, alpha: 1)
        ])
        line = CTLineCreateWithAttributedString(text)
        textBounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        radians = CGFloat(settings.angle) * .pi / 180
        let rotated = textBounds.applying(CGAffineTransform(rotationAngle: radians))
        let available = displayed.insetBy(dx: 24, dy: 24)
        guard available.width > 0, available.height > 0, textBounds.width > 0, textBounds.height > 0 else {
            throw PDFError.watermarkSettings
        }
        scale = min(1, available.width / rotated.width, available.height / rotated.height)
        let halfHeight = rotated.height * scale / 2
        let y: CGFloat
        switch settings.position {
        case .top: y = available.maxY - halfHeight
        case .center: y = available.midY
        case .bottom: y = available.minY + halfHeight
        }
        center = CGPoint(x: available.midX, y: y)
    }
}
