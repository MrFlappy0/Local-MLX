import Foundation

/// Starts an `npx` server through `node`.
///
/// macOS refuses to execute a file that a sandboxed app downloaded, so the package's script cannot
/// be run directly. `node` reads it as it reads the rest of the package, and the server keeps the
/// app's sandbox.
nonisolated enum LocalMCPNodeLauncher {
    /// Variable holding the script that finds a package's command.
    static let finderVariable = "LOCALMLX_FIND_BIN"

    /// Prints the file behind the command of the package named by its first argument.
    static let finderScript = """
    const fs = require('fs'), path = require('path');
    const spec = process.argv[1];
    const at = spec.lastIndexOf('@');
    const name = at > 0 ? spec.slice(0, at) : spec;
    for (const dir of process.env.PATH.split(':')) {
      const local = dir.endsWith(path.join('node_modules', '.bin'));
      const root = local ? path.join(dir, '..', name) : path.join(dir, '..', 'lib', 'node_modules', name);
      let bin;
      try { bin = JSON.parse(fs.readFileSync(path.join(root, 'package.json'), 'utf8')).bin; } catch { continue; }
      const file = typeof bin === 'string' ? bin : bin && (bin[name.split('/').pop()] || Object.values(bin)[0]);
      if (file) { process.stdout.write(path.join(root, file)); process.exit(0); }
    }
    process.stderr.write('No command found in ' + spec);
    process.exit(1);
    """

    /// The `npx` arguments that start the same server through `node`, or `nil` when the command is
    /// not the plain `npx -y <package> …` form.
    static func arguments(command: String, arguments: [String]) -> [String]? {
        guard URL(filePath: command).lastPathComponent == "npx" else { return nil }
        let rest = arguments.drop { $0 == "-y" || $0 == "--yes" }
        guard let package = rest.first, !package.hasPrefix("-") else { return nil }
        let serverArguments = rest.dropFirst().map { " " + quoted($0) }.joined()
        let script = "bin=\"$(node -e \"$\(finderVariable)\" -- \(quoted(package)))\" && exec node \"$bin\""
        return ["-y", "--package", package, "-c", script + serverArguments]
    }

    /// One word for the shell, whatever it holds.
    static func quoted(_ word: String) -> String {
        "'" + word.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
