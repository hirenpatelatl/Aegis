import fs from 'fs';
import path from 'path';
import { spawn } from 'child_process';
import os from 'os';

const AEGIS_DIR = path.join(os.homedir(), '.aegis');
const JOBS_FILE = path.join(AEGIS_DIR, 'jobs.json');
const EVENTS_FILE = path.join(AEGIS_DIR, 'events.jsonl');

console.log('🛡️ Aegis Runner Started');
console.log(`Watching: ${JOBS_FILE}`);

function logEvent(type, data) {
    const event = {
        timestamp: new Date().toISOString(),
        type: type,
        data: data
    };
    fs.appendFileSync(EVENTS_FILE, JSON.stringify(event) + '\n');
}

async function runJob(job, allJobs) {
    console.log(`🚀 Starting Job: ${job.title} (ID: ${job.id})`);
    logEvent('job_start_runner', { id: job.id, title: job.title });

    // Expand tilde in working directory
    const wd = job.workingDirectory.replace(/^~($|\/|\\)/, `${os.homedir()}$1`);
    
    // We use bash -c to ensure we have the user's environment
    const child = spawn('bash', ['-c', `gemini ask '${job.prompt.replace(/'/g, "'\\''")}' < /dev/null`], {
        cwd: wd,
        env: { ...process.env, PATH: `/opt/homebrew/bin:/usr/local/bin:${process.env.PATH}` },
        shell: true
    });

    job.output = '';
    
    child.stdout.on('data', (data) => {
        const text = data.toString();
        job.output += text;
        logEvent('job_output', { id: job.id, delta: text });
        // Update the main jobs file so UI sees it (throttled in production, but okay here)
        saveJobs(allJobs);
    });

    child.stderr.on('data', (data) => {
        const text = data.toString();
        job.output += text;
        logEvent('job_output_err', { id: job.id, delta: text });
        saveJobs(allJobs);
    });

    child.on('close', (code) => {
        console.log(`✅ Job Finished: ${job.title} (Exit Code: ${code})`);
        job.phase = code === 0 ? 'Completed' : 'Failed';
        logEvent('job_complete', { id: job.id, status: code.toString() });
        saveJobs(allJobs);
    });
}

function saveJobs(jobs) {
    fs.writeFileSync(JOBS_FILE, JSON.stringify(jobs, null, 2));
}

// Poll for "Backlog" jobs marked with a special trigger or just jobs that should start
setInterval(() => {
    try {
        if (!fs.existsSync(JOBS_FILE)) return;
        const jobs = JSON.parse(fs.readFileSync(JOBS_FILE, 'utf8'));
        
        // Look for jobs in 'In Progress' phase but with no output yet (newly triggered)
        // or we can use a custom 'Queued' phase.
        const pending = jobs.filter(j => j.phase === 'In Progress' && j.output === '');
        
        for (const job of pending) {
            // Mark as "running" locally so we don't double-start
            job.output = 'Initializing...'; 
            saveJobs(jobs);
            runJob(job, jobs);
        }
    } catch (err) {
        // Silently handle read/write collisions
    }
}, 1000);
