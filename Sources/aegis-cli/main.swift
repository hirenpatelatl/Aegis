import Foundation

let args = ProcessInfo.processInfo.arguments

guard args.count > 1 else {
    print("🛡️ Aegis CLI")
    print("Usage:")
    print("  aegis-cli status          - Show telemetry and job counts")
    print("  aegis-cli add \"T\" \"P\"     - Add a job to backlog")
    print("  aegis-cli list            - List all jobs")
    print("  aegis-cli start [id]      - Start a job (trigger AI)")
    print("  aegis-cli log             - Tail the JSONL events")
    exit(0)
}

let command = args[1]
let storage = AegisStorage.shared

switch command {
case "status":
    let events = storage.tailEvents(last: 5)
    let jobs = storage.loadJobs()
    print("Status: \(events.last?.data["ram"] ?? "No telemetry")")
    print("Jobs: \(jobs.count) total (\(jobs.filter { $0.phase == .completed }.count) completed)")

case "add":
    guard args.count >= 4 else {
        print("Error: Provide title and prompt.")
        exit(1)
    }
    let title = args[2]
    let prompt = args[3]
    var jobs = storage.loadJobs()
    let job = GeminiJob(title: title, prompt: prompt)
    jobs.append(job)
    storage.saveJobs(jobs)
    storage.log(type: "job_added", data: ["id": job.id.uuidString, "title": title, "source": "cli"])
    print("✅ Job added to backlog: \(job.id.uuidString)")

case "list":
    let jobs = storage.loadJobs()
    for job in jobs {
        print("[\(job.phase.rawValue.padding(toLength: 12, withPad: " ", startingAt: 0))] \(job.id.uuidString.prefix(8))... \(job.title)")
    }

case "start":
    guard args.count >= 3 else {
        print("Error: Provide job ID (or prefix).")
        exit(1)
    }
    let idPrefix = args[2]
    var jobs = storage.loadJobs()
    if let index = jobs.firstIndex(where: { $0.id.uuidString.hasPrefix(idPrefix) }) {
        let jobId = jobs[index].id
        print("🚀 Starting job: \(jobs[index].title)")
        storage.log(type: "job_triggered_cli", data: ["id": jobId.uuidString])
        // In a real app, we'd notify the running app via a socket or file watcher.
        // For this prototype, the UI app will reload the jobs file on next refresh or we can trigger it here.
        print("Notice: Job marked for execution. (The Aegis app must be running to process background execution in this prototype)")
    } else {
        print("Error: Job not found.")
    }

case "log":
    print("📄 Tailing last 20 events from JSONL:")
    let events = storage.tailEvents(last: 20)
    for event in events {
        let date = event.timestamp.formatted(date: .omitted, time: .standard)
        print("[\(date)] \(event.type.padding(toLength: 12, withPad: " ", startingAt: 0)) \(event.data)")
    }

default:
    print("Unknown command: \(command)")
}