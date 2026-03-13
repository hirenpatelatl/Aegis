import SwiftUI

struct ContentView: View {
    @State private var store = AegisStore()
    @State private var editingJobId: UUID?
    @State private var currentTitle = ""
    @State private var currentPrompt = ""
    @State private var currentWD = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Developer").path
    @State private var currentModel = "gemini-2.0-flash"
    @State private var selectedJob: GeminiJob?
    
    @FocusState private var focusedField: Field?
    
    enum Field {
        case title, prompt, wd, model
    }
    
    var body: some View {
        HSplitView {
            // Left Side: Editor
            VStack(alignment: .leading, spacing: 16) {
                Text(editingJobId == nil ? "NEW PROMPT" : "EDIT PROMPT")
                    .font(.headline)
                
                TextField("Job Title", text: $currentTitle)
                    .textFieldStyle(.roundedBorder)
                    .focused($focusedField, equals: .title)
                
                HStack {
                    VStack(alignment: .leading) {
                        Text("MODEL").font(.caption).bold()
                        TextField("Model ID", text: $currentModel)
                            .textFieldStyle(.roundedBorder)
                            .focused($focusedField, equals: .model)
                    }
                    VStack(alignment: .leading) {
                        Text("WORKING DIRECTORY").font(.caption).bold()
                        TextField("WD", text: $currentWD)
                            .textFieldStyle(.roundedBorder)
                            .focused($focusedField, equals: .wd)
                    }
                }
                
                Text("PROMPT BODY")
                    .font(.subheadline)
                
                TextEditor(text: $currentPrompt)
                    .font(.system(.body, design: .monospaced))
                    .focused($focusedField, equals: .prompt)
                    .frame(minHeight: 250)
                    .border(Color.gray.opacity(0.2))
                
                HStack {
                    if editingJobId != nil {
                        Button("Cancel") { resetEditor() }
                    }
                    Spacer()
                    Button(editingJobId == nil ? "Add to Backlog" : "Save Changes") {
                        saveJob()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(currentTitle.isEmpty || currentPrompt.isEmpty)
                }
                
                Divider()
                
                VStack(alignment: .leading) {
                    Text("SYSTEM STATS").font(.caption).bold()
                    Text("RAM: \(store.ramUsage)")
                    Text("Jobs: \(store.jobs.count)")
                    Button("Refresh Stats") { store.refreshTelemetry() }
                }
                .padding()
                .background(Color.gray.opacity(0.1))
                .cornerRadius(8)
                
                Spacer()
            }
            .padding()
            .frame(minWidth: 300, maxWidth: 400)
            
            // Right Side: Kanban
            HStack(spacing: 12) {
                PhaseColumnView(title: "BACKLOG", phase: .backlog, store: store, selectedJob: $selectedJob, onEdit: editJob)
                PhaseColumnView(title: "IN PROGRESS", phase: .inProgress, store: store, selectedJob: $selectedJob, onEdit: nil)
                PhaseColumnView(title: "COMPLETED", phase: .completed, store: store, selectedJob: $selectedJob, onEdit: nil)
                PhaseColumnView(title: "FAILED", phase: .failed, store: store, selectedJob: $selectedJob, onEdit: nil)
            }
            .padding()
            .frame(maxWidth: .infinity)
        }
        .onAppear {
            store.refreshTelemetry()
            focusedField = .title
        }
        .sheet(item: $selectedJob) { job in
            JobDetailView(job: job, store: store)
        }
    }
    
    private func resetEditor() {
        editingJobId = nil
        currentTitle = ""
        currentPrompt = ""
        currentWD = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Developer").path
        currentModel = "gemini-2.0-flash"
        focusedField = .title
    }
    
    private func saveJob() {
        if let id = editingJobId, let index = store.jobs.firstIndex(where: { $0.id == id }) {
            store.jobs[index].title = currentTitle
            store.jobs[index].prompt = currentPrompt
            store.jobs[index].workingDirectory = currentWD
            store.jobs[index].modelId = currentModel
        } else {
            store.addJob(title: currentTitle, prompt: currentPrompt, workingDirectory: currentWD, modelId: currentModel)
        }
        resetEditor()
    }
    
    private func editJob(_ job: GeminiJob) {
        editingJobId = job.id
        currentTitle = job.title
        currentPrompt = job.prompt
        currentWD = job.workingDirectory
        currentModel = job.modelId
        focusedField = .title
    }
}

struct PhaseColumnView: View {
    let title: String
    let phase: JobPhase
    var store: AegisStore
    @Binding var selectedJob: GeminiJob?
    var onEdit: ((GeminiJob) -> Void)?
    
    var body: some View {
        VStack(alignment: .leading) {
            Text(title).font(.caption).bold().foregroundColor(.secondary)
            Divider()
            let phaseJobs = store.jobs.filter { $0.phase == phase }
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(phaseJobs) { job in
                        JobItemCard(job: job, store: store, selectedJob: $selectedJob, onEdit: onEdit)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(8)
        .background(Color.black.opacity(0.03))
        .cornerRadius(8)
    }
}

struct JobItemCard: View {
    let job: GeminiJob
    var store: AegisStore
    @Binding var selectedJob: GeminiJob?
    var onEdit: ((GeminiJob) -> Void)?
    
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(job.title).font(.subheadline).bold()
                Spacer()
                if let onEdit = onEdit {
                    Button(action: { onEdit(job) }) {
                        Image(systemName: "pencil")
                    }.buttonStyle(.plain)
                }
            }
            Text(job.prompt).font(.caption).lineLimit(1).foregroundColor(.secondary)
            HStack {
                Button("View") { selectedJob = job }.buttonStyle(.link).font(.caption)
                Spacer()
                if job.phase == .backlog {
                    Button("Start") { store.runJob(job) }.controlSize(.small)
                } else if job.phase == .failed {
                    Button("Retry") { store.retryJob(job) }
                        .controlSize(.small)
                        .buttonStyle(.bordered)
                }
            }
        }
        .padding(8)
        .background(Color(NSColor.windowBackgroundColor))
        .cornerRadius(6)
        .shadow(radius: 1)
    }
}

struct JobDetailView: View {
    let job: GeminiJob
    var store: AegisStore
    @Environment(\.dismiss) var dismiss
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading) {
                    Text(job.title).font(.title).bold()
                    Text("Phase: \(job.phase.rawValue)").font(.subheadline).foregroundColor(.secondary)
                }
                Spacer()
                
                Button(action: { 
                    store.duplicateJob(job)
                    dismiss()
                }) {
                    Label("Clone to Backlog", systemImage: "doc.on.doc")
                }
                .buttonStyle(.bordered)
                
                if job.phase == .inProgress {
                    Button(action: { 
                        store.failJob(job)
                        dismiss()
                    }) {
                        Label("Mark as Failed", systemImage: "exclamationmark.triangle")
                    }
                    .buttonStyle(.bordered)
                    .foregroundColor(.red)
                }
            }
            
            Divider()
            
            VStack(alignment: .leading, spacing: 8) {
                Text("ORIGINAL PROMPT").font(.caption).bold().foregroundColor(.secondary)
                Text(job.prompt)
                    .font(.body)
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.gray.opacity(0.1))
                    .cornerRadius(8)
                
                Text("WORKING DIRECTORY").font(.caption).bold().foregroundColor(.secondary).padding(.top, 4)
                Text(job.workingDirectory).font(.caption).monospaced()
            }
            
            VStack(alignment: .leading, spacing: 8) {
                Text("GEMINI OUTPUT").font(.caption).bold().foregroundColor(.secondary)
                ScrollView {
                    Text(job.output.isEmpty ? "Waiting for output..." : job.output)
                        .font(.system(.body, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                        .background(Color.black)
                        .foregroundColor(.green)
                        .cornerRadius(8)
                }
            }
            
            HStack {
                Spacer()
                Button("Close") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding()
        .frame(width: 700, height: 600)
    }
}