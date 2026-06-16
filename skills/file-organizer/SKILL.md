# File Organizer SOP

Use this skill when the user asks to organize, clean up, or archive local files.

## Workflow

1. **Infer Target Directory**: Ask the user or deduce the target directory (default: `Downloads` folder).
2. **Scan Directory**: Use `file.read` to list the files in the target directory.
3. **Propose Move Plan**: Group files logically by extensions (e.g. Documents, Images, Archives, Executables, Media).
4. **Present Plan**: Describe the planned file transfers clearly.
5. **Execute Transfers**: Perform the file moves using the `shell.run` or `file.write` tools only AFTER explicit user approval.

## Required Tools

- file.read
- shell.run

## Safety Policy

- NEVER delete files.
- NEVER move files outside the selected directory without confirmation.
- Always provide a safe, reversible plan first.
