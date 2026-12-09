// Teenage Mutant Ninja Turtles: Shredder's Revenge (PC) autosplitter
//
// Timing as speedrun.com's rules have it: the timer starts the moment a player gets control in Episode 1, and the run
// ends when the final boss's health bar is completely drained. Splits after every episode: the moment the screen has
// fully faded to black after its clear screen, before its ending cutscene (or, a setting, when its boss's health bar is
// drained). Works in Arcade and Story, solo and co-op. No timer offset needed (the old "14 s after hold to skip" offset is
// the manual way of doing the same start).
//
// How it finds the game's memory: TMNT.exe is a .NET program, so its objects aren't at fixed offsets from TMNT.exe.
// Instead the script searches the game's compiled code for three byte patterns (signatures) that contain the
// addresses of the game's global objects (the context manager, the active scene, the game info), checks each one
// against the others, and follows fields from there. The game only compiles that code once a stage starts, so the
// search runs (four times a second) until it's found; the addresses then hold for as long as the game runs.
// If an episode has been running a while and they still aren't found, a message says so.

state("TMNT") {}

startup
{
	settings.Add("splits", true, "Split after each episode (the screen fully black after its clear screen)");
	settings.Add("boss", false, "Split when the boss's health reaches 0, instead of at the fade to black");
	settings.SetToolTip("boss", "When its health bar is empty. Two bosses: when both are. Mid-bosses don't split. Episode 16 has its own setting below.");
	// (the game's own titles: lvlEpisodeName01-16)
	string[] episodes = {
		"Jaw-Breaking News!", "Big Apple, 3 PM", "Mutants Over Broadway!", "Rumble in the Zoo", "King of the Spill",
		"Mall Meltdown", "Roof Running Reptiles!", "Panic in the Sky!", "Crisis at Coney Island!", "A Few Screws Loose",
		"Dinosaur Stampede!", "It Won't Fly!", "Technodrome Redux", "The Lost Archenemies", "Outworld Strangeoids",
		"Wrath of the Lady"
	};
	for (int i = 1; i <= 15; i++)
		settings.Add("ep" + i, true, "Episode " + i + ": " + episodes[i - 1], "splits");
	settings.Add("end_boss", true, "End when Super Shredder's health bar is drained (the leaderboard's end)");
	settings.SetToolTip("end_boss", "Off: the last split is Episode 16's fade to black after its clear screen instead.");
	settings.Add("il", false, "Individual episode mode");
	settings.SetToolTip("il", "Start on gaining control in any episode; its split (the fade to black, or the boss's health) ends it.");
	settings.Add("reset_menu", true, "Reset when you return to the main menu (during a run)");
	settings.Add("igt", false, "Game time = the game's own stage timer");
	settings.SetToolTip("igt", "Compare against Game Time to see it. The leaderboards are real time, this is for reference.");
	settings.Add("debug", false, "Debug messages (DebugView)");

	// Each episode's bosses, by their health bars' names: all of them drained is its boss split, and Episode 16's the run's
	// end. (The mid-bosses aren't here: General Traag in 13, Krang in 15, the Statue of Tyranny in 16.)
	vars.Bosses = new Dictionary<int, string[]> {
		{ 1, new[] { "mnuBebopName" } },
		{ 2, new[] { "mnuRocksteadyName" } },
		{ 3, new[] { "mnuTurtleTenderizerName" } },
		{ 4, new[] { "mnuDirtbagName", "mnuGroundchuckName" } },
		{ 5, new[] { "mnuRatKingName" } },
		{ 6, new[] { "mnuTempestraName" } },
		{ 7, new[] { "mnuBebopName", "mnuRocksteadyName" } },
		{ 8, new[] { "mnuWingnutName" } },
		{ 9, new[] { "mnuLeatherheadName" } },
		{ 10, new[] { "mnuMetalHeadName" } },
		{ 11, new[] { "mnuCaptainZoraxName" } },
		{ 12, new[] { "mnuBaxterStockmanName" } },
		{ 13, new[] { "mnuChromeDomeName" } },
		{ 14, new[] { "mnuSlashName" } },
		{ 15, new[] { "mnuShredderName" } },
		{ 16, new[] { "mnuSuperShredderName" } },
	};

	// ---- The game's memory: field offsets (64-bit .NET Framework layout of the game's classes) ----
	var o = new Dictionary<string, int> {
		// ContextManager
		{ "cm.contexts", 0x18 },        // List<ContextInfo> _contextInfo (the last is the current context)
		{ "cm.fade", 0x78 },            // FadeFX _fadeFX (the screen's fade between contexts)
		{ "fade.state", 0x08 },         // FadeState _fadeState: 0 faded in, 1 faded out (black), 2 fading in, 3 fading out
		{ "ci.context", 0x10 },         // ContextInfo.Context
		{ "ci.path", 0x18 },            // ContextInfo.Path (string)
		// Stage (the stage's context)
		{ "stage.nextScene", 0x10 },    // string _nextScenePath (set while switching rooms)
		{ "stage.data", 0x30 },         // StageData _stageData
		{ "stage.scenes", 0x40 },       // List<Scene2d> _scenes (its rooms)
		// StageData
		{ "sd.index", 0x68 },           // int Index
		{ "sd.episode", 0x6C },         // int EpisodeNumber
		{ "sd.last", 0x72 },            // bool IsLastLevel
		// Scene2d
		{ "scene.players", 0x38 },      // Dictionary<PlayerInfo, IPlayer> _players
		{ "scene.hud", 0x80 },          // GameHUD HUD (MainHUD in a stage)
		// MainHUD
		{ "hud.bossGauges", 0x2C8 },    // List<BossGauge> _bossGauges
		{ "hud.completed", 0x35C },     // bool _levelCompleted (message 74: the episode's clear)
		// BossGauge
		{ "bg.name", 0x08 },            // MenuTextControl Name
		{ "bg.gauge", 0x38 },           // AnimatedGaugeBar Gauge
		{ "text.loc", 0x160 },          // MenuTextControl.Text (LocID)
		{ "loc.id", 0x08 },             // LocID._id (string)
		{ "gauge.current", 0x1F0 },     // float _currentRatio (what the bar shows)
		{ "gauge.target", 0x1F8 },      // float _targetRatio
		{ "gauge.duration", 0x200 },    // float _animationDuration (0.1 s once the boss has been hit)
		// Player
		{ "obj.active", 0x1F },         // bool GameObject2d._active
		{ "actor.fsm", 0x160 },         // FSM Actor2d._fsm
		{ "fsm.state", 0x10 },          // byte FSM._currentState
		{ "player.info", 0x580 },       // GamePlayerInfo Player._pInfo
		{ "info.hp", 0x3C },            // int GamePlayerInfo.HP (what a player's health is read from in the game, too)
		// GameInfo
		{ "gi.stageData", 0x10 },       // StageData _currentStageData
		{ "gi.mode", 0x58 },            // GameMode (0 Story, 1 Arcade, 2 Survival)
		{ "gi.arcadeTime", 0x6C },      // float ArcadeSessionTime (the stages before this one)
		{ "gi.stageTime", 0x84 },       // float TimeInStage
		// .NET's own
		{ "list.items", 0x08 }, { "list.size", 0x18 }, { "array.data", 0x10 },
		{ "dict.entries", 0x10 }, { "dict.count", 0x38 }, { "entry.size", 0x18 }, { "entry.value", 0x08 }, { "entry.hash", 0x10 },
		{ "string.length", 0x08 }, { "string.chars", 0x0C },
	};
	vars.O = o;

	// ---- The signatures: in the JIT-compiled code, each holds the address of a static field's slot ----
	// Two forms of each, the code depending on where Windows puts the game's data:
	//   [0] below 2 GB: a 32-bit address in the instruction (mov reg, [address]). PCs with bottom-up ASLR turned off.
	//   [1] anywhere: a 64-bit address loaded first (mov reg, address; mov reg, [reg]). Windows' normal setting.
	string any4 = " ?? ?? ?? ?? ", any8 = any4 + any4;
	// Player.HasControl: ContextManager.Singleton (its states 64, 88, 73 make it the game's only match)
	string hasControl = " 39 ?? E8" + any4 + "48 8B D0 48 B9" + any8 + "E8" + any4 + "48 85 C0 74 ?? " +
		"48 8B 40 ?? 48 85 C0 74 ?? 83 78 08 00 0F 94 C0 0F B6 C0 85 C0 74 ?? 48 8B 86" + any4 + "0F B6 40 ?? " +
		"83 F8 40 74 ?? 83 F8 58 74 ?? 83 F8 49";
	vars.SigContextManager = new SigScanTarget[] {
		new SigScanTarget(4, "48 8B ?? 25" + any4 + hasControl),
		new SigScanTarget(2, "48 ??" + any8 + "48 8B ??" + hasControl)
	};
	// Stage.ShouldUpdateTimeInStage: Scene2d.Active (checked: one of the stage's own rooms)
	string shouldUpdate = " 48 85 ?? 74 ?? E8" + any4 + "84 C0 74 ?? 33 C0 48 83 C4 28 C3 B8 01 00 00 00 48 83 C4 28 C3";
	vars.SigActiveScene = new SigScanTarget[] {
		new SigScanTarget(8, "48 83 EC 28 48 8B ?? 25" + any4 + shouldUpdate),
		new SigScanTarget(6, "48 83 EC 28 48 ??" + any8 + "48 8B ??" + shouldUpdate)
	};
	// GameInfo.Singleton (two other singletons share its shape: checked by its stage data being the stage's)
	string create = " 75 ?? 48 B9" + any8 + "E8" + any4 + "48 8B F0 48 8B CE E8" + any4;
	vars.SigGameInfo = new SigScanTarget[] {
		new SigScanTarget(9, "56 48 83 EC 20 48 83 3C 25" + any4 + "00" + create + "B9" + any4 + "48 8B D6 E8" + any4 +
			"48 8B 14 25" + any4 + "48 8B C2 48 85 C0 74"),
		new SigScanTarget(7, "56 48 83 EC 20 48 ??" + any8 + "48 83 ?? 00" + create + "48 B9" + any8 + "48 8B D6 E8" + any4 +
			"48 ??" + any8 + "48 8B ?? 48 8B C2 48 85 C0 74")
	};

	vars.Debug = false; // (the debug setting: update keeps it, the startup's settings being only its builder)
	vars.Log = (Action<string>)(text => { if (vars.Debug) print("[TMNT] " + text); });
	// A stage's context (Stage, by its type's name; "Stage:" when started from the game's entry point setting)
	vars.IsStage = (Func<string, bool>)(path => path.StartsWith("Paris.Game.System.Stage,") || path.StartsWith("Stage:"));

	// Every match of a signature (either form) in the game's JIT-compiled code (its private executable memory), as the
	// static slot addresses they hold
	vars.FindSlots = (Func<Process, SigScanTarget[], List<IntPtr>>)((proc, forms) => {
		var found = new List<IntPtr>();
		foreach (var page in proc.MemoryPages(true)) {
			if (page.Type != MemPageType.MEM_PRIVATE || page.State != MemPageState.MEM_COMMIT)
				continue;
			if ((page.Protect & (MemPageProtect.PAGE_EXECUTE_READWRITE | MemPageProtect.PAGE_EXECUTE_READ)) == 0)
				continue;
			var scanner = new SignatureScanner(proc, page.BaseAddress, (int)page.RegionSize);
			for (int form = 0; form < forms.Length; form++)
				foreach (IntPtr at in scanner.ScanAll(forms[form])) {
					long address = form == 0 ? proc.ReadValue<int>(at) : proc.ReadValue<long>(at);
					if (address > 0x10000 && address < 0x7FFFFFFF0000) {
						var slot = new IntPtr(address);
						if (!found.Contains(slot))
							found.Add(slot);
					}
				}
		}
		return found;
	});

	// ---- The message when the game's data can't be found ----
	// Whether a stage has been started, told without the signatures: its context's path is a string in the game's
	// memory (and not before a stage). A .NET string's characters start 12 bytes into an object aligned to 8. This reads
	// all the game's data (a third of a second or so): on a thread of its own.
	vars.StageStarted = (Func<Process, bool>)(proc => {
		byte[] want = System.Text.Encoding.Unicode.GetBytes("Paris.Game.System.Stage, TMNT,");
		const int chunk = 0x10000, step = chunk - 0x100;
		foreach (var page in proc.MemoryPages(true)) {
			if (page.Type != MemPageType.MEM_PRIVATE || page.State != MemPageState.MEM_COMMIT ||
			    page.Protect != MemPageProtect.PAGE_READWRITE)
				continue;
			long size = (long)(ulong)page.RegionSize;
			for (long from = 0; from < size; from += step) {
				byte[] data;
				if (!proc.ReadBytes(new IntPtr(page.BaseAddress.ToInt64() + from), (int)Math.Min(chunk, size - from), out data))
					continue;
				for (int i = 4; i + want.Length <= data.Length; i += 8) {
					int n = 0;
					while (n < want.Length && data[i + n] == want[n])
						n++;
					if (n == want.Length)
						return true;
				}
			}
		}
		return false;
	});
	vars.ShowMessage = (Action<string>)(text => System.Windows.Forms.MessageBox.Show(text, "TMNT autosplitter", System.Windows.Forms.MessageBoxButtons.OK, System.Windows.Forms.MessageBoxIcon.Warning));
}

init
{
	refreshRate = 60;
	vars.SlotContextManager = IntPtr.Zero;
	vars.SlotActiveScene = IntPtr.Zero;
	vars.SlotGameInfo = IntPtr.Zero;
	vars.NextScan = DateTime.MinValue;
	vars.ScanCount = 0;
	vars.NextCheck = DateTime.Now.AddSeconds(30); // (the message: checked every 30 s until everything's found)
	vars.StageChecks = 0;      // (checks in a row that saw a stage started)
	vars.Told = false;         // (the message shown: once per game session)
	vars.HadControl = false;   // (a player's had control in this stage visit: the start is the first time)
	vars.FirstControl = false; // (that first time: this tick)
	vars.Cleared = false;      // (this stage visit's clear screen came: its fade to black is the split)
	vars.ClearedEpisode = 0;
	vars.ClearedLast = false;
	vars.BossHealth = new Dictionary<string, bool>(); // (this stage visit's bosses: whether each has health left)
	vars.BossesDown = false;   // (all the episode's bosses' bars drained)
	vars.BossSplit = false;    // (this stage visit split on them: not again at its fade to black)
	vars.StoryTime = 0.0;      // (game time: story mode's finished stages, the game keeping no total of its own)
	vars.Ended = false;
	vars.LastGameTime = 0.0;
	vars.HeldBack = false;

	Func<IntPtr, int, IntPtr> ptr = (a, off) => a == IntPtr.Zero ? IntPtr.Zero : game.ReadPointer(a + off);
	Func<IntPtr, string> str = s => {
		if (s == IntPtr.Zero)
			return "";
		int n = game.ReadValue<int>(s + (int)vars.O["string.length"]);
		return n <= 0 || n > 512 ? "" : game.ReadString(s + (int)vars.O["string.chars"], ReadStringType.UTF16, n * 2, "");
	};
	vars.Ptr = ptr;
	vars.Str = str;

	// The list's items (pointers)
	vars.ListItems = (Func<IntPtr, List<IntPtr>>)(list => {
		var items = new List<IntPtr>();
		if (list == IntPtr.Zero)
			return items;
		int size = game.ReadValue<int>(list + (int)vars.O["list.size"]);
		IntPtr arr = ptr(list, (int)vars.O["list.items"]);
		for (int i = 0; i < size && i < 64 && arr != IntPtr.Zero; i++)
			items.Add(game.ReadPointer(arr + (int)vars.O["array.data"] + 8 * i));
		return items;
	});

	// The current context: (its object, its path)
	vars.CurrentContext = (Func<Tuple<IntPtr, string>>)(() => {
		IntPtr cm = vars.SlotContextManager == IntPtr.Zero ? IntPtr.Zero : game.ReadPointer((IntPtr)vars.SlotContextManager);
		var infos = vars.ListItems(ptr(cm, (int)vars.O["cm.contexts"]));
		if (infos.Count == 0)
			return Tuple.Create(IntPtr.Zero, "");
		IntPtr info = infos[infos.Count - 1];
		return Tuple.Create(ptr(info, (int)vars.O["ci.context"]), str(ptr(info, (int)vars.O["ci.path"])));
	});

	// The signatures' slots, each checked against the others: the context manager's current context must be a stage
	// for the scene's and the game info's checks (the code they come from is only compiled once a stage plays)
	vars.Resolve = (Action)(() => {
		var watch = System.Diagnostics.Stopwatch.StartNew();
		if (vars.SlotContextManager == IntPtr.Zero) {
			foreach (IntPtr slot in vars.FindSlots(game, vars.SigContextManager)) {
				IntPtr cm = game.ReadPointer(slot);
				if (cm != IntPtr.Zero && vars.ListItems(ptr(cm, (int)vars.O["cm.contexts"])).Count > 0) {
					vars.SlotContextManager = slot;
					vars.Log("context manager slot 0x" + slot.ToString("X"));
					break;
				}
			}
		}
		var ctx = vars.CurrentContext();
		bool inStage = vars.SlotContextManager != IntPtr.Zero && vars.IsStage(ctx.Item2);
		IntPtr stage = inStage ? ctx.Item1 : IntPtr.Zero;
		var rooms = vars.ListItems(ptr(stage, (int)vars.O["stage.scenes"]));
		IntPtr stageData = ptr(stage, (int)vars.O["stage.data"]);
		if (inStage && vars.SlotActiveScene == IntPtr.Zero)
			foreach (IntPtr slot in vars.FindSlots(game, vars.SigActiveScene))
				if (rooms.Contains(game.ReadPointer(slot))) {
					vars.SlotActiveScene = slot;
					vars.Log("active scene slot 0x" + slot.ToString("X"));
					break;
				}
		if (inStage && vars.SlotGameInfo == IntPtr.Zero && stageData != IntPtr.Zero)
			foreach (IntPtr slot in vars.FindSlots(game, vars.SigGameInfo))
				if (ptr(game.ReadPointer(slot), (int)vars.O["gi.stageData"]) == stageData) {
					vars.SlotGameInfo = slot;
					vars.Log("game info slot 0x" + slot.ToString("X"));
					break;
				}
		vars.ScanCount++;
		if (vars.ScanCount <= 3 || vars.SlotGameInfo != IntPtr.Zero)
			vars.Log("search " + vars.ScanCount + " took " + watch.ElapsedMilliseconds + " ms");
	});

	// The message, when a stage has been started for at least 90 s (four checks, longer than its load takes) and what the
	// splitter needs (or the game time, when it's wanted) still isn't found
	vars.Check = (Action<bool>)(wantGameTime => {
		try {
			vars.StageChecks = vars.StageStarted(game) ? vars.StageChecks + 1 : 0;
			vars.Log("not found yet; checks that saw a stage: " + vars.StageChecks);
			bool noSplits = vars.SlotContextManager == IntPtr.Zero || vars.SlotActiveScene == IntPtr.Zero;
			if (vars.StageChecks >= 4 && !vars.Told && (noSplits || (wantGameTime && vars.SlotGameInfo == IntPtr.Zero))) {
				vars.Told = true;
				string missing = (vars.SlotContextManager == IntPtr.Zero ? " ContextManager" : "") +
				                 (vars.SlotActiveScene == IntPtr.Zero ? " Scene2d" : "") +
				                 (vars.SlotGameInfo == IntPtr.Zero ? " GameInfo" : "");
				string versions = "";
				foreach (var module in game.ModulesWow64Safe())
					if (module.ModuleName.ToLower() == "tmnt.exe" || module.ModuleName.ToLower() == "clrjit.dll")
						versions += "\n" + module.ModuleName + " " + module.FileVersionInfo.FileVersion + " (" +
						            new System.IO.FileInfo(module.FileName).Length + " bytes)";
				vars.ShowMessage("The autosplitter can't find the game's data, so " +
					(noSplits ? "it won't start or split" : "its game time won't work") + " until this is fixed.\n\n" +
					"The usual reasons are a different version of the game from the one the script was made for, or a mod that " +
					"changes the game's code. Try it without mods first.\n\n" +
					"If it still happens, send this to whoever gave you the script (Ctrl+C copies it):\n" +
					"Not found:" + missing + versions);
			}
		} catch (Exception e) { // (the game closing)
			vars.Log("check failed: " + e.Message);
		}
	});

	// Whether any player has control (Player.HasControl: active, alive, not in a cutscene (64), sucked into a portal
	// (88), celebrating (73) or waiting for the game to load (89), the stage not switching rooms)
	vars.AnyControl = (Func<IntPtr, IntPtr, bool>)((scene, stage) => {
		if (scene == IntPtr.Zero || str(ptr(stage, (int)vars.O["stage.nextScene"])) != "")
			return false;
		IntPtr dict = ptr(scene, (int)vars.O["scene.players"]);
		IntPtr entries = ptr(dict, (int)vars.O["dict.entries"]);
		int count = dict == IntPtr.Zero ? 0 : game.ReadValue<int>(dict + (int)vars.O["dict.count"]);
		for (int i = 0; i < count && i < 8 && entries != IntPtr.Zero; i++) {
			IntPtr e = entries + (int)vars.O["array.data"] + i * (int)vars.O["entry.size"];
			if (game.ReadValue<int>(e + (int)vars.O["entry.hash"]) < 0)
				continue;
			IntPtr player = game.ReadPointer(e + (int)vars.O["entry.value"]);
			if (player == IntPtr.Zero || game.ReadValue<byte>(player + (int)vars.O["obj.active"]) == 0)
				continue;
			IntPtr info = ptr(player, (int)vars.O["player.info"]);
			if (info == IntPtr.Zero || game.ReadValue<int>(info + (int)vars.O["info.hp"]) <= 0)
				continue;
			byte st = game.ReadValue<byte>(ptr(player, (int)vars.O["actor.fsm"]) + (int)vars.O["fsm.state"]);
			if (st != 89 && st != 64 && st != 88 && st != 73)
				return true;
		}
		return false;
	});

	// The boss health bars on screen: (the boss's name, what its bar shows: 1 full, 0 empty). An empty one has to be one
	// that's finished draining, not a wrong read (see update).
	vars.BossBars = (Func<IntPtr, List<Tuple<string, float>>>)(hud => {
		var bars = new List<Tuple<string, float>>();
		foreach (IntPtr g in vars.ListItems(ptr(hud, (int)vars.O["hud.bossGauges"]))) {
			IntPtr loc = ptr(ptr(g, (int)vars.O["bg.name"]), (int)vars.O["text.loc"]);
			string name = str(ptr(loc, (int)vars.O["loc.id"]));
			IntPtr gauge = ptr(g, (int)vars.O["bg.gauge"]);
			if (name == "" || gauge == IntPtr.Zero)
				continue;
			float shown = game.ReadValue<float>(gauge + (int)vars.O["gauge.current"]);
			bool drained = shown == 0f && game.ReadValue<float>(gauge + (int)vars.O["gauge.target"]) == 0f &&
			               game.ReadValue<float>(gauge + (int)vars.O["gauge.duration"]) == 0.1f;
			if (drained || (shown > 0f && shown <= 1f))
				bars.Add(Tuple.Create(name, shown));
		}
		return bars;
	});

	current.inStage = false;
	current.path = "";
	current.episode = 0;
	current.lastLevel = false;
	current.control = false;
	current.completed = false;
	current.bossesDown = false;
	current.fade = 0;
	current.stageTime = 0f;
	current.arcadeTime = 0f;
	current.mode = -1;
}

update
{
	vars.Debug = settings["debug"];
	if ((vars.SlotContextManager == IntPtr.Zero || vars.SlotActiveScene == IntPtr.Zero || vars.SlotGameInfo == IntPtr.Zero) &&
	    DateTime.Now >= vars.NextScan) {
		vars.NextScan = DateTime.Now.AddMilliseconds(250);
		try {
			vars.Resolve();
		} catch (Exception e) { // (the game still starting: its memory not readable yet)
			vars.Log("search failed: " + e.Message);
		}
		if (!vars.Told && DateTime.Now >= vars.NextCheck) {
			vars.NextCheck = DateTime.Now.AddSeconds(30);
			bool wantGameTime = settings["igt"];
			System.Threading.Tasks.Task.Run((Action)(() => vars.Check(wantGameTime)));
		}
	}

	List<Tuple<string, float>> bars = null;
	try {
		var ctx = vars.CurrentContext();
		IntPtr context = ctx.Item1;
		current.path = ctx.Item2;
		IntPtr cmObj = vars.SlotContextManager == IntPtr.Zero ? IntPtr.Zero : game.ReadPointer((IntPtr)vars.SlotContextManager);
		IntPtr fade = vars.Ptr(cmObj, (int)vars.O["cm.fade"]);
		if (fade != IntPtr.Zero)
			current.fade = game.ReadValue<int>(fade + (int)vars.O["fade.state"]);
		current.inStage = vars.IsStage(current.path) && context != IntPtr.Zero;
		IntPtr stage = current.inStage ? context : IntPtr.Zero;
		IntPtr stageData = vars.Ptr(stage, (int)vars.O["stage.data"]);
		current.episode = stageData == IntPtr.Zero ? 0 : game.ReadValue<int>(stageData + (int)vars.O["sd.episode"]);
		current.lastLevel = stageData != IntPtr.Zero && game.ReadValue<byte>(stageData + (int)vars.O["sd.last"]) != 0;
		IntPtr scene = current.inStage && vars.SlotActiveScene != IntPtr.Zero ? game.ReadPointer((IntPtr)vars.SlotActiveScene) : IntPtr.Zero;
		IntPtr hud = vars.Ptr(scene, (int)vars.O["scene.hud"]);
		current.control = vars.AnyControl(scene, stage);
		current.completed = hud != IntPtr.Zero && game.ReadValue<byte>(hud + (int)vars.O["hud.completed"]) != 0;
		bars = vars.BossBars(hud);
		IntPtr gi = vars.SlotGameInfo == IntPtr.Zero ? IntPtr.Zero : game.ReadPointer((IntPtr)vars.SlotGameInfo);
		if (gi != IntPtr.Zero) {
			current.mode = game.ReadValue<int>(gi + (int)vars.O["gi.mode"]);
			current.stageTime = game.ReadValue<float>(gi + (int)vars.O["gi.stageTime"]);
			current.arcadeTime = game.ReadValue<float>(gi + (int)vars.O["gi.arcadeTime"]);
		}
	} catch (Exception) { // (the game just starting or closing: its memory not readable this tick)
		return false;
	}

	// (a read caught mid-move: .NET's garbage collector moves the game's objects, mostly while it loads but sometimes in
	// play, and a few ticks' reads can see them half-moved. Impossible values keep the last good ones.)
	if (current.fade < 0 || current.fade > 3)
		current.fade = old.fade;
	if (current.mode < -1 || current.mode > 2)
		current.mode = old.mode;
	if (current.episode < 0 || current.episode > 16) {
		current.episode = 0;
		current.lastLevel = false;
	}
	if (float.IsNaN(current.stageTime) || current.stageTime < 0 || current.stageTime > 3600)
		current.stageTime = old.stageTime;
	if (float.IsNaN(current.arcadeTime) || current.arcadeTime < 0 || current.arcadeTime > 360000)
		current.arcadeTime = old.arcadeTime;

	// A new stage visit: its first control is a start, its bosses and its clear still to come. Told by the game's stage timer
	// starting over while the screen's black or fading in (not by the stage object's address: that can move in play). Not on
	// the tick the screen goes black, the split's.
	if (current.stageTime < 1f && old.stageTime < 1f && (current.fade == 2 || (current.fade == 1 && old.fade == 1))) {
		vars.HadControl = false;
		vars.Cleared = false;
		vars.BossHealth = new Dictionary<string, bool>();
		vars.BossesDown = false;
		vars.BossSplit = false;
	}
	vars.FirstControl = current.control && !vars.HadControl;
	if (current.control)
		vars.HadControl = true;
	// The episode's clear, while the picture's showing: two reads in a row that agree
	if (current.inStage && current.episode > 0 && current.fade == 0 && current.completed == old.completed &&
	    current.completed != vars.Cleared) {
		vars.Cleared = current.completed;
		vars.ClearedEpisode = current.episode;
		vars.ClearedLast = current.lastLevel;
		vars.Log((current.completed ? "cleared: episode " : "not cleared after all: episode ") + current.episode);
	}
	// The episode's bosses: a bar is drained once it's been seen with health, then empty (a new boss's bar can still show the
	// last one's empty one for an instant). Each is remembered, a second boss's bar taking a drained one's place.
	var health = (Dictionary<string, bool>)vars.BossHealth;
	foreach (var bar in bars) {
		bool some = bar.Item2 > 0f;
		if (health.ContainsKey(bar.Item1) ? health[bar.Item1] != some : some) {
			health[bar.Item1] = some;
			vars.Log("boss " + bar.Item1 + (some ? " has health" : " drained") + " (stage time " + current.stageTime + ")");
		}
	}
	var bosses = (Dictionary<int, string[]>)vars.Bosses;
	int episode = current.episode;
	if (current.inStage && bosses.ContainsKey(episode))
		vars.BossesDown = bosses[episode].All(name => health.ContainsKey(name) && !health[name]);
	current.bossesDown = vars.BossesDown;

	if (current.path != old.path)
		vars.Log("context " + current.path + " episode " + current.episode);
	if (current.fade != old.fade)
		vars.Log("fade " + old.fade + " -> " + current.fade + " (" + current.path + ")");
	if (current.control != old.control || current.completed != old.completed)
		vars.Log("episode " + current.episode + " control " + current.control + " completed " + current.completed +
		         " stage time " + current.stageTime);
	// (story mode's game time: each finished stage's time kept, the game resetting its stage timer)
	if (current.mode == 0 && old.stageTime > 0.5f && current.stageTime < old.stageTime)
		vars.StoryTime += old.stageTime;
}

start
{
	if (!vars.FirstControl)
		return false;
	if (settings["il"] || current.episode == 1) {
		vars.Ended = false;
		vars.StoryTime = 0.0;
		vars.LastGameTime = 0.0;
		vars.Log("start: episode " + current.episode);
		return true;
	}
	return false;
}

split
{
	if (vars.Ended)
		return false;
	// The bosses' health bars drained: Episode 16's is the run's end, the others' their splits when that's the setting
	if (current.bossesDown && !old.bossesDown && !vars.BossSplit && settings[current.lastLevel ? "end_boss" : "boss"]) {
		vars.BossSplit = true;
		vars.Log("boss down: episode " + current.episode);
		if (current.lastLevel || settings["il"]) {
			vars.Ended = true;
			return true;
		}
		return settings["ep" + current.episode];
	}
	// After an episode: the screen fully black after its clear screen (the last one's only when the run doesn't end on
	// the boss; the others' not when the boss was their split)
	if (vars.Cleared && current.fade == 1 && old.fade != 1) {
		vars.Cleared = false;
		vars.Log("fade to black after episode " + vars.ClearedEpisode);
		if (vars.ClearedLast) {
			if (settings["end_boss"])
				return false;
			vars.Ended = true;
			return true;
		}
		if (vars.BossSplit)
			return false;
		if (settings["il"]) {
			vars.Ended = true;
			return true;
		}
		return vars.ClearedEpisode >= 1 && vars.ClearedEpisode <= 15 && settings["ep" + vars.ClearedEpisode];
	}
	return false;
}

reset
{
	return settings["reset_menu"] && timer.CurrentPhase == TimerPhase.Running && current.path != old.path &&
	       current.path.StartsWith("Paris.Game.Menu.MainMenu,");
}

gameTime
{
	if (!settings["igt"])
		return null;
	double seconds = current.mode == 0 ? vars.StoryTime + current.stageTime : current.arcadeTime + current.stageTime;
	// (read between the game's two writes at a stage's end, the stage's time counted twice for one tick: a jump of more
	// than a second is held back that one tick; still there the next, it's real (LiveSplit was busy a while))
	if (seconds > vars.LastGameTime + 1.0 && vars.LastGameTime > 0 && !vars.HeldBack) {
		vars.HeldBack = true;
		return TimeSpan.FromSeconds(vars.LastGameTime);
	}
	vars.HeldBack = false;
	vars.LastGameTime = seconds;
	return TimeSpan.FromSeconds(seconds);
}

isLoading
{
	return settings["igt"]; // (game time only from the game's timer)
}

exit
{
	vars.SlotContextManager = IntPtr.Zero;
	vars.SlotActiveScene = IntPtr.Zero;
	vars.SlotGameInfo = IntPtr.Zero;
}
