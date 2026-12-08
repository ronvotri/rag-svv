using System;
using System.IO;
using System.IO.Compression;
using System.Diagnostics;
using System.Collections.Generic;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Web.Script.Serialization;

// Stable launcher lives outside version folders. Updates never touch save data.
class Launcher {
    static readonly string Root = AppDomain.CurrentDomain.BaseDirectory.TrimEnd(Path.DirectorySeparatorChar);
    static readonly JavaScriptSerializer Json = new JavaScriptSerializer { MaxJsonLength = 65536 };
    static string Full(string path) { return Path.GetFullPath(path); }
    static string Hex(byte[] bytes) { return BitConverter.ToString(bytes).Replace("-", "").ToLowerInvariant(); }
    static long Number(Dictionary<string,object> row, string key) {
        object value = row[key];
        if (!(value is int) && !(value is long)) throw new Exception("Invalid numeric field: " + key);
        return Convert.ToInt64(value);
    }
    static Dictionary<string,object> Read(string file) {
        if (new FileInfo(file).Length > 65536) throw new Exception("Metadata exceeds limit");
        return Json.Deserialize<Dictionary<string,object>>(File.ReadAllText(file, Encoding.UTF8));
    }
    static Dictionary<string,object> Verify(string file) {
        var env = Read(file);
        byte[] raw = Convert.FromBase64String((string)env["payload"]);
        byte[] signature = Convert.FromBase64String((string)env["signature"]);
        if (raw.Length > 16384 || signature.Length != 384) throw new Exception("Invalid envelope");
        using (var rsa = new RSACryptoServiceProvider()) {
            using (var reader = new StreamReader(typeof(Launcher).Assembly.GetManifestResourceStream("UpdatePublic")))
                rsa.FromXmlString(reader.ReadToEnd());
            if (!rsa.VerifyData(raw, "SHA256", signature)) throw new Exception("Update signature rejected");
        }
        var data = Json.Deserialize<Dictionary<string,object>>(new UTF8Encoding(false, true).GetString(raw));
        if (Number(data,"schema") != 1 || (string)data["app"] != "votri.rag-svv" || (string)data["channel"] != "stable" ||
            (string)data["platform"] != "windows" || (string)data["entry"] != "Game.exe" || Number(data,"sequence") < 1 ||
            Number(data,"size") < 1 || Number(data,"size") > 2147483648L ||
            !Regex.IsMatch((string)data["sha256"], "^[a-f0-9]{64}$") ||
            !Regex.IsMatch((string)data["version"], "^[A-Za-z0-9_.-]{1,64}$")) throw new Exception("Invalid update contract");
        var url = new Uri((string)data["url"]);
        if (url.Scheme != "https" || url.UserInfo != "") throw new Exception("HTTPS required");
        return data;
    }
    static string VersionDirectory(string id) {
        if (!Regex.IsMatch(id, "^[0-9]+-[a-f0-9]{12}$")) throw new Exception("Invalid installed version");
        string directory = Path.Combine(Root, "versions", id);
        if ((File.GetAttributes(directory) & FileAttributes.ReparsePoint) != 0) throw new Exception("Version link rejected");
        return directory;
    }
    static Dictionary<string,object> Current(string pointer) {
        string id = (string)Read(Path.Combine(Root,pointer))["id"];
        string dir = VersionDirectory(id);
        var release = Verify(Path.Combine(dir,"release.json"));
        if (id != Number(release,"sequence") + "-" + ((string)release["sha256"]).Substring(0,12)) throw new Exception("Pointer mismatch");
        return release;
    }
    static string SafeEntry(string name) {
        if (String.IsNullOrEmpty(name) || name.Contains("\\") || name.Contains(":") || name.StartsWith("/")) throw new Exception("Unsafe package path");
        string[] pieces = name.TrimEnd('/').Split('/');
        foreach (string part in pieces) {
            if (part == "" || part == "." || part == ".." || part.EndsWith(".") || part.EndsWith(" ") ||
                Regex.IsMatch(part, "[<>\"|?*\\x00-\\x1f]")) throw new Exception("Unsafe package path");
            string lower = part.ToLowerInvariant();
            if (lower.StartsWith("profile") || lower == "user-data" || lower == "user_data" || lower == "saves" || lower == ".godot" ||
                lower == "svv-client.json" || lower == "release.json" || lower == "current.json" ||
                Regex.IsMatch(lower.Split('.')[0], "^(con|prn|aux|nul|com[1-9]|lpt[1-9])$")) throw new Exception("Protected package path");
        }
        return String.Join(Path.DirectorySeparatorChar.ToString(), pieces);
    }
    static long InspectZip(string archive) {
        long total = 0; bool game = false, pck = false;
        var names = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        using (var zip = ZipFile.OpenRead(archive)) {
            if (zip.Entries.Count > 2048) throw new Exception("Too many package files");
            foreach (var entry in zip.Entries) {
                string safe = SafeEntry(entry.FullName);
                if (!names.Add(safe) || ((entry.ExternalAttributes >> 16) & 0xf000) == 0xa000) throw new Exception("Duplicate/link entry rejected");
                total = checked(total + entry.Length);
                if (total > 4294967296L) throw new Exception("Expanded package too large");
                game |= entry.FullName == "Game.exe" && entry.Length > 0;
                pck |= entry.FullName == "Game.pck" && entry.Length > 0;
            }
        }
        if (!game || !pck) throw new Exception("Native game files missing");
        return total;
    }
    static Dictionary<string,object> VerifyPackage(string manifest, string archive) {
        var release = Verify(manifest);
        if (new FileInfo(archive).Length != Number(release,"size")) throw new Exception("Incomplete download");
        using (var sha = SHA256.Create()) using (var input = File.OpenRead(archive))
            if (Hex(sha.ComputeHash(input)) != (string)release["sha256"]) throw new Exception("Package checksum rejected");
        InspectZip(archive);
        return release;
    }
    static void WritePointer(string id) {
        string temp = Path.Combine(Root,"pointer-" + Guid.NewGuid().ToString("N") + ".tmp");
        File.WriteAllText(temp,Json.Serialize(new Dictionary<string,object>{{"id",id}}),new UTF8Encoding(false));
        string current = Path.Combine(Root,"current.json");
        if (File.Exists(current)) File.Replace(temp,current,Path.Combine(Root,"previous.json"),true);
        else File.Move(temp,current);
    }
    static void WaitForGame(int pid) {
        if (pid <= 0) throw new Exception("Missing game process");
        try {
            var process = Process.GetProcessById(pid);
            string path = Full(process.MainModule.FileName);
            if (!path.StartsWith(Full(Path.Combine(Root,"versions")) + Path.DirectorySeparatorChar,StringComparison.OrdinalIgnoreCase))
                throw new Exception("Refusing to stop or update an unrelated process");
            if (!process.WaitForExit(60000)) throw new Exception("Game is still running");
        } catch (ArgumentException) { /* Already exited after requesting update. */ }
    }
    static void Install(string manifest, string archive) {
        var release = VerifyPackage(manifest,archive);
        if (File.Exists(Path.Combine(Root,"current.json")) && Number(Current("current.json"),"sequence") >= Number(release,"sequence"))
            throw new Exception("An older or identical update cannot replace this version");
        string versions = Path.Combine(Root,"versions");
        Directory.CreateDirectory(versions);
        if ((File.GetAttributes(versions) & FileAttributes.ReparsePoint) != 0) throw new Exception("Version directory link rejected");
        long need = InspectZip(archive) + new FileInfo(archive).Length + 67108864;
        if (new DriveInfo(Path.GetPathRoot(Root)).AvailableFreeSpace < need) throw new Exception("Not enough free space");
        string id = Number(release,"sequence") + "-" + ((string)release["sha256"]).Substring(0,12);
        string final = Path.Combine(versions,id);
        if (Directory.Exists(final)) {
            // A manual rollback keeps the newer directory. Reuse it only after
            // comparing every application file against the signed archive.
            VersionDirectory(id);
            Verify(Path.Combine(final,"release.json"));
            using (var zip = ZipFile.OpenRead(archive)) foreach (var entry in zip.Entries) {
                if (entry.FullName.EndsWith("/")) continue;
                string installed = Path.Combine(final,SafeEntry(entry.FullName));
                if (!File.Exists(installed) || new FileInfo(installed).Length != entry.Length ||
                    (File.GetAttributes(installed) & FileAttributes.ReparsePoint) != 0) throw new Exception("Retained version differs from update");
                using (var sha = SHA256.Create()) using (var source = entry.Open()) using (var target = File.OpenRead(installed))
                    if (Hex(sha.ComputeHash(source)) != Hex(sha.ComputeHash(target))) throw new Exception("Retained version checksum rejected");
            }
            WritePointer(id);
            return;
        }
        string stage = Path.Combine(versions,"stage-" + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(stage);
        using (var zip = ZipFile.OpenRead(archive)) foreach (var entry in zip.Entries) {
            string target = Path.Combine(stage,SafeEntry(entry.FullName));
            if (entry.FullName.EndsWith("/")) { Directory.CreateDirectory(target); continue; }
            Directory.CreateDirectory(Path.GetDirectoryName(target));
            using (var source = entry.Open()) using (var output = new FileStream(target,FileMode.CreateNew)) source.CopyTo(output);
        }
        File.Copy(manifest,Path.Combine(stage,"release.json"));
        Directory.Move(stage,final); // Previous installation remains intact on any failure.
        WritePointer(id);
    }
    static bool StartGame() {
        Current("current.json");
        string id = (string)Read(Path.Combine(Root,"current.json"))["id"];
        string dir = VersionDirectory(id);
        string token = Guid.NewGuid().ToString("N");
        string health = Path.Combine(dir,"boot-" + token + ".ok");
        var info = new ProcessStartInfo(Path.Combine(dir,"Game.exe")) { WorkingDirectory = dir, UseShellExecute = false };
        info.EnvironmentVariables["SVV_UPDATE_ROOT"] = Root;
        info.EnvironmentVariables["SVV_UPDATE_BOOT_TOKEN"] = token;
        var config = Read(Path.Combine(Root,"svv-client.json"));
        if (config.ContainsKey("user_home")) {
            string home = Full((string)config["user_home"]);
            Directory.CreateDirectory(home);
            foreach (string key in new[]{"APPDATA","XDG_DATA_HOME","XDG_CONFIG_HOME","XDG_CACHE_HOME"}) info.EnvironmentVariables[key] = home;
        }
        info.EnvironmentVariables["SVV_WORLD_BOSS_QA_SANDBOX"] = "1";
        info.Arguments = "--fullscreen -- --offline-test --no-native --offline-native-destinations --offline-mvp-menu-preview --offline-mvp-wallet-preview";
        var game = Process.Start(info);
        for (int i=0;i<1200;i++) {
            if (File.Exists(health)) { File.Delete(health); return true; }
            if (game.HasExited) return false;
            Thread.Sleep(100);
        }
        // Do not kill a slow game or switch versions while it is still running.
        if (!game.HasExited) throw new Exception("Game startup has not confirmed readiness; keep current version until it closes");
        return false;
    }
    static void LaunchWithFallback() {
        if (StartGame()) return;
        if (!File.Exists(Path.Combine(Root,"previous.json"))) throw new Exception("Game exited before startup completed");
        Current("previous.json");
        WritePointer((string)Read(Path.Combine(Root,"previous.json"))["id"]);
        if (!StartGame()) throw new Exception("Both versions failed to start; save data was not changed");
    }
    [STAThread] static int Main(string[] args) {
        try {
            string mutexKey;
            using (var hash = SHA256.Create()) mutexKey = Hex(hash.ComputeHash(Encoding.UTF8.GetBytes(Root))).Substring(0,20);
            using (var gate = new Mutex(false,"Local\\SVVUpdate-" + mutexKey)) {
                if (!gate.WaitOne(0)) throw new Exception("Another update/start is in progress");
                try {
                    if (args.Length == 3 && args[0] == "--validate") { VerifyPackage(args[1],args[2]); return 0; }
                    if (args.Length == 3 && args[0] == "--install") { Install(args[1],args[2]); return 0; }
                    if (args.Length == 4 && args[0] == "--apply") { VerifyPackage(args[1],args[2]); WaitForGame(Int32.Parse(args[3])); Install(args[1],args[2]); }
                    else if (args.Length == 2 && args[0] == "--rollback") { WaitForGame(Int32.Parse(args[1])); Current("previous.json"); WritePointer((string)Read(Path.Combine(Root,"previous.json"))["id"]); }
                    else if (args.Length != 0) throw new Exception("Invalid launcher arguments");
                    LaunchWithFallback();
                    return 0;
                } finally { gate.ReleaseMutex(); }
            }
        } catch (Exception error) {
            File.WriteAllText(Path.Combine(Root,"update-error.txt"),error.Message);
            if (args.Length == 4 && args[0] == "--apply") {
                try { WaitForGame(Int32.Parse(args[3])); if (File.Exists(Path.Combine(Root,"current.json"))) LaunchWithFallback(); }
                catch (Exception recovery) { File.AppendAllText(Path.Combine(Root,"update-error.txt"),"\n" + recovery.Message); }
            }
            if (args.Length == 0) System.Windows.Forms.MessageBox.Show(error.Message,"Votri Valley - Update");
            return 1;
        }
    }
}
