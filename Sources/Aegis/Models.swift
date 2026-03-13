import Foundation
import Observation

@Observable
public class GeminiJob: Identifiable, Codable {
    public var id = UUID()
    public var title: String
    public var prompt: String
    public var phase: JobPhase = .backlog
    public var output: String = ""
    public var workingDirectory: String = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Developer").path
    public var modelId: String = "gemini-2.0-flash" // Stable default
    public var createdAt: Date = Date()
    
    public init(title: String, prompt: String, phase: JobPhase = .backlog, workingDirectory: String? = nil, modelId: String? = nil) {
        self.title = title
        self.prompt = prompt
        self.phase = phase
        if let wd = workingDirectory { self.workingDirectory = wd }
        if let mod = modelId { self.modelId = mod }
    }
    
    enum CodingKeys: String, CodingKey {
        case id, title, prompt, phase, output, workingDirectory, modelId, createdAt
    }
    
    public required init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        prompt = try container.decode(String.self, forKey: .prompt)
        phase = try container.decode(JobPhase.self, forKey: .phase)
        output = try container.decode(String.self, forKey: .output)
        workingDirectory = try container.decodeIfPresent(String.self, forKey: .workingDirectory) ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Developer").path
        modelId = try container.decodeIfPresent(String.self, forKey: .modelId) ?? "gemini-2.0-flash"
        createdAt = try container.decode(Date.self, forKey: .createdAt)
    }
    
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encode(prompt, forKey: .prompt)
        try container.encode(phase, forKey: .phase)
        try container.encode(output, forKey: .output)
        try container.encode(workingDirectory, forKey: .workingDirectory)
        try container.encode(modelId, forKey: .modelId)
        try container.encode(createdAt, forKey: .createdAt)
    }
}

@Observable
class AegisStore {
    var jobs: [GeminiJob] = []
    var lastCheckTime: Date?
    var ramUsage: String = "Checking..."
    var activeProjects: [String] = ["SyncNotes", "SyncNotesInbox", "Aegis"]
    
    private var syncTimer: Timer?

    init() {
        self.jobs = AegisStorage.shared.loadJobs()
        startSyncTimer()
    }
    
    private func startSyncTimer() {
        syncTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { _ in
            // We only refresh from disk if we aren't actively running a job locally
            // to avoid race conditions between disk and memory
            if !self.jobs.contains(where: { $0.phase == .inProgress }) {
                self.refreshFromDisk()
            }
        }
    }
    
    func refreshFromDisk() {
        let diskJobs = AegisStorage.shared.loadJobs()
        if diskJobs.count != self.jobs.count {
            self.jobs = diskJobs
        }
    }
    
    func runJob(_ job: GeminiJob) {
        job.phase = .inProgress
        job.output = ""
        AegisStorage.shared.saveJobs(self.jobs)
        
        Task {
            let task = Process()
            task.launchPath = "/bin/bash"
            
            // Fix environment and AUTHORIZE YOLO
            var env = ProcessInfo.processInfo.environment
            env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/Users/krusty/Developer/tools/bin:/usr/bin:/bin:/usr/sbin:/sbin"
            env["GEMINI_CLI_ENABLE_YOLO"] = "true"
            task.environment = env
            
            let safePrompt = job.prompt.replacingOccurrences(of: "'", with: "'\\''")
            // Use --yolo and --model flags
            task.arguments = ["-c", "gemini ask --yolo --model '\(job.modelId)' --prompt '\(safePrompt)' < /dev/null"]
            
            let wd = (job.workingDirectory as NSString).expandingTildeInPath
            task.currentDirectoryPath = wd
            
            let pipe = Pipe()
            task.standardOutput = pipe
            task.standardError = pipe
            task.standardInput = Pipe() // Ensure non-interactive
            
            pipe.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                if !data.isEmpty {
                    if let text = String(data: data, encoding: .utf8) {
                        Task { @MainActor in
                            job.output += text
                        }
                    }
                }
            }
            
            do {
                try task.run()
                task.waitUntilExit()
                
                await MainActor.run {
                    job.phase = task.terminationStatus == 0 ? .completed : .failed
                    AegisStorage.shared.saveJobs(self.jobs)
                    pipe.fileHandleForReading.readabilityHandler = nil
                }
            } catch {
                await MainActor.run {
                    job.output = "Execution Error: \(error.localizedDescription)"
                    job.phase = .failed
                    AegisStorage.shared.saveJobs(self.jobs)
                    pipe.fileHandleForReading.readabilityHandler = nil
                }
            }
        }
    }
    
    func addJob(title: String, prompt: String, workingDirectory: String? = nil, modelId: String? = nil) {
        let job = GeminiJob(title: title, prompt: prompt, workingDirectory: workingDirectory, modelId: modelId)
        jobs.insert(job, at: 0)
        AegisStorage.shared.saveJobs(jobs)
    }

    func duplicateJob(_ job: GeminiJob) {
        addJob(title: job.title, prompt: job.prompt, workingDirectory: job.workingDirectory, modelId: job.modelId)
    }

    func failJob(_ job: GeminiJob) {
        job.phase = .failed
        AegisStorage.shared.saveJobs(jobs)
    }
    
    func refreshTelemetry() {
        lastCheckTime = Date()
        // ... ram usage logic ...
    }
}