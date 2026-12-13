import Foundation

/// Text preparation for the existing Knowledge embedding flow.
/// Keeps the original heading context, whole-line chunks, and 1000/200 targets.
enum HanlinKnowledgeChunking {
    static func chunks(from content: String) -> [String] {
        let lines = content.components(separatedBy: .newlines)
        var chunks: [String] = []
        var currentChunk = ""
        var currentLevel1: String? = nil
        var currentLevel2: String? = nil

        // 辅助函数：统计行首连续 '#' 数量
        func headerLevel(of line: String) -> Int {
            var count = 0
            for ch in line {
                if ch == "#" { count += 1 } else { break }
            }
            return count
        }

        // 辅助函数：判断 chunk 是否包含正文（非标题且非空）
        func chunkHasBody(_ chunk: String) -> Bool {
            let chunkLines = chunk.components(separatedBy: "\n")
            if let firstLine = chunkLines.first,
               firstLine.trimmingCharacters(in: .whitespaces).hasPrefix("#") {
                let level = headerLevel(of: firstLine)
                var startIndex = 1
                if level == 1, chunkLines.count > 1,
                   chunkLines[1].trimmingCharacters(in: .whitespaces).hasPrefix("#") {
                    startIndex = 2
                }
                for i in startIndex..<chunkLines.count {
                    let line = chunkLines[i].trimmingCharacters(in: .whitespaces)
                    if !line.isEmpty && !line.hasPrefix("#") {
                        return true
                    }
                }
                return false
            }
            return true
        }

        // 根据标题规则构造初步 chunk
        for line in lines {
            let trimmedLine = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmedLine.hasPrefix("#") {
                let level = headerLevel(of: trimmedLine)
                if level == 1 {
                    if !currentChunk.isEmpty {
                        chunks.append(currentChunk.trimmingCharacters(in: .whitespacesAndNewlines))
                    }
                    currentLevel1 = trimmedLine
                    currentLevel2 = nil
                    currentChunk = trimmedLine
                    continue
                } else if level == 2 {
                    if !currentChunk.isEmpty {
                        chunks.append(currentChunk.trimmingCharacters(in: .whitespacesAndNewlines))
                    }
                    currentLevel2 = trimmedLine
                    if let l1 = currentLevel1 {
                        currentChunk = l1 + "\n" + trimmedLine
                    } else {
                        currentChunk = trimmedLine
                    }
                    continue
                } else if level == 3 {
                    if !currentChunk.isEmpty {
                        chunks.append(currentChunk.trimmingCharacters(in: .whitespacesAndNewlines))
                    }
                    var headerContext = ""
                    if let l1 = currentLevel1 { headerContext += l1 + "\n" }
                    if let l2 = currentLevel2 { headerContext += l2 + "\n" }
                    headerContext += trimmedLine
                    currentChunk = headerContext
                    continue
                }
            }
            if currentChunk.isEmpty {
                currentChunk = trimmedLine
            } else {
                currentChunk += "\n" + trimmedLine
            }
        }
        if !currentChunk.isEmpty {
            chunks.append(currentChunk.trimmingCharacters(in: .whitespacesAndNewlines))
        }

        // 过滤掉仅包含标题但无正文的 chunk（如果存在其他正文内容）
        let bodyChunksCount = chunks.filter { chunkHasBody($0) }.count
        if bodyChunksCount > 0 {
            chunks = chunks.filter { chunk in
                let linesInChunk = chunk.components(separatedBy: "\n")
                if let firstLine = linesInChunk.first,
                   firstLine.trimmingCharacters(in: .whitespaces).hasPrefix("#") {
                    let level = headerLevel(of: firstLine)
                    if (level == 1 || level == 2) && !chunkHasBody(chunk) {
                        return false
                    }
                }
                return true
            }
        }

        // 针对正文超长的 chunk 进行拆分：在换行符处断开，并确保重叠部分为完整行
        let maxChunkLength = 1000
        let overlapMinLength = 200
        let refinedChunks: [String] = chunks.flatMap { chunk -> [String] in
            if chunk.count <= maxChunkLength { return [chunk] }

            // 提取开头连续的标题行（只处理开头部分的标题，后续内容均视为正文）
            let allLines = chunk.components(separatedBy: "\n")
            var headerLines: [String] = []
            var bodyLines: [String] = []
            var reachedBody = false
            for line in allLines {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if !reachedBody && trimmed.hasPrefix("#") {
                    headerLines.append(line)
                } else {
                    reachedBody = true
                    bodyLines.append(line)
                }
            }
            let headerText = headerLines.joined(separator: "\n")

            // 使用累积行的方式构造子段，保证在换行处分段
            var segments: [String] = []
            var currentSegmentLines: [String] = []
            var currentLength = 0
            var idx = 0
            func flushSegment() {
                if !currentSegmentLines.isEmpty {
                    let segmentBody = currentSegmentLines.joined(separator: "\n")
                    let segment = headerText.isEmpty ? segmentBody : headerText + "\n" + segmentBody
                    segments.append(segment.trimmingCharacters(in: .whitespacesAndNewlines))
                }
            }
            while idx < bodyLines.count {
                let line = bodyLines[idx]
                // 计算当前行长度（包含换行符）
                let lineLen = line.count + 1
                // A complete oversized line is still one indivisible input unit.
                // Consuming it in an empty segment guarantees forward progress.
                if currentSegmentLines.isEmpty || currentLength + lineLen <= maxChunkLength {
                    currentSegmentLines.append(line)
                    currentLength += lineLen
                    idx += 1
                } else {
                    // 达到拆分要求，在当前换行处结束当前子段
                    flushSegment()
                    // 计算重叠部分：从当前段末尾向上累计足够 overlapMinLength 的完整行
                    var overlapLines: [String] = []
                    var overlapLength = 0
                    for overlapLine in currentSegmentLines.reversed() {
                        overlapLines.insert(overlapLine, at: 0)
                        overlapLength += overlapLine.count + 1
                        if overlapLength >= overlapMinLength { break }
                    }
                    // Keep the original overlap when it fits. Drop only blocking
                    // leading overlap lines so the pending line can be consumed next.
                    while !overlapLines.isEmpty && overlapLength + lineLen > maxChunkLength {
                        overlapLength -= overlapLines.removeFirst().count + 1
                    }
                    currentSegmentLines = overlapLines
                    currentLength = overlapLength
                }
            }
            flushSegment()
            return segments
        }

        return refinedChunks
    }
}
