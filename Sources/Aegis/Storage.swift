import Foundation

public struct AegisEvent: Codable {
    public let timestamp: Date
    public let type: String // "telemetry", "job_start", "job_output", "job_complete"
    public let data: [String: String]
}

public class AegisStorage {
    public static let shared = AegisStorage()
    private let fileManager = FileManager.default
    
    private var baseDir: URL {
        let home = fileManager.homeDirectoryForCurrentUser
        return home.appendingPathComponent(".aegis")
    }
    
    private var eventsFile: URL {
        return baseDir.appendingPathComponent("events.jsonl")
    }
    
    private var jobsFile: URL {
        return baseDir.appendingPathComponent("jobs.json")
    }
    
    init() {
        try? fileManager.createDirectory(at: baseDir, withIntermediateDirectories: true)
    }
    
    public func log(type: String, data: [String: String]) {
        let event = AegisEvent(timestamp: Date(), type: type, data: data)
        if let jsonData = try? JSONEncoder().encode(event),
           let jsonString = String(data: jsonData, encoding: .utf8) {
            let line = jsonString + "\n"
            if let handle = try? FileHandle(forWritingTo: eventsFile) {
                handle.seekToEndOfFile()
                handle.write(line.data(using: .utf8)!)
                handle.closeFile()
            } else {
                try? line.write(to: eventsFile, atomically: true, encoding: .utf8)
            }
        }
    }
    
    public func saveJobs(_ jobs: [GeminiJob]) {
        if let data = try? JSONEncoder().encode(jobs) {
            try? data.write(to: jobsFile)
        }
    }
    
    public func loadJobs() -> [GeminiJob] {
        if let data = try? Data(contentsOf: jobsFile),
           let jobs = try? JSONDecoder().decode([GeminiJob].self, from: data) {
            return jobs
        }
        return []
    }
    
    public func tailEvents(last n: Int = 10) -> [AegisEvent] {
        guard let content = try? String(contentsOf: eventsFile) else { return [] }
        let lines = content.components(separatedBy: .newlines).filter { !$0.isEmpty }
        return lines.suffix(n).compactMap { line in
            try? JSONDecoder().decode(AegisEvent.self, from: line.data(using: .utf8)!)
        }
    }
}