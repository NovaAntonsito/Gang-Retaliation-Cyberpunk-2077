module GangRetaliation

// 2026-12-11 (RedFalcon: "if someone tries to follow them, it'll keep going and i'd like it to be somewhat realistic"):
// walking routes along the game's own sidewalks, crossings and footpaths. The walk graph is baked by
// build/build_lanes.py into r6/tweaks/GangRetaliation/lanes.yaml (GRLanes.walk*). A route is planned with A* a few
// hundred steps per frame, then walked as short legs (each leg is a normal navmesh move, so the walker still steps
// around people and props). Ticked from init.lua four times a second. Dev tests only for now.

public class GRRouteWalker {
    public let id: EntityID;
    public let dest: Vector4;
    public let move: moveMovementType;
    public let scared: Bool;
    public let calmed: Bool;
    public let hasLeader: Bool;
    public let leader: EntityID;
    public let tag: String;
    public let state: Int32;        // 0 = waiting to be planned, 1 = walking
    public let startAt: Float;
    public let began: Float;
    public let points: array<Vector4>;
    public let idx: Int32;
    public let sentAt: Float;
    public let samplePos: Vector4;
    public let sampleAt: Float;
    public let stillSince: Float;
    public let skips: Int32;
    public let lastLog: Float;
    public let routeLen: Float;
    public let turnAt: Float;       // last check for a runner coming back at V (TurnedBack)
    public let turnPos: Vector4;
    public let turnRun: Float;      // metres closed on V in a row
    public let turnBacks: Int32;
    public let awayUntil: Float;    // > 0 = running straight away from V, then the route is planned again
    public let awayPos: Vector4;
    public let legIdx: Int32;       // closest he has come to the current point, and since when (NoProgress)
    public let legBest: Float;
    public let legBestAt: Float;
}

public class GRWalkRoutes extends ScriptableSystem {
    private let m_loaded: Bool;
    // 2026-12-30 (RedProfiler: 90-160 ms on the first route, 25 ms per planning step): loaded a block at a time in the
    // background, nodes by 50 m square (build_lanes.py), and the route search runs a little each frame (PlanFrame).
    private let m_loadGroup: Int32;
    private let m_loadBlock: Int32;
    private let m_cell: array<Int32>;
    private let m_cellNode: array<Int32>;
    private let m_cols: Int32;
    private let m_rows: Int32;
    private let m_cellSize: Float;
    private let m_minX: Float;
    private let m_minY: Float;
    private let m_nodeCount: Int32;
    private let m_nodes: array<Float>;
    private let m_adj: array<Float>;
    private let m_edges: array<Float>;
    private let m_adjOff: array<Int32>;
    private let m_edgeOff: array<Int32>;
    private let m_comp: array<Int32>;
    private let m_walkers: array<ref<GRRouteWalker>>;
    private let m_lastTickAt: Float;

    // A* state (one route planned at a time)
    private let m_planning: Bool;
    private let m_planId: EntityID;
    private let m_stamp: Int32;
    private let m_seen: array<Int32>;
    private let m_closed: array<Int32>;
    private let m_g: array<Float>;
    private let m_came: array<Int32>;
    private let m_cameEdge: array<Int32>;
    private let m_heapN: array<Int32>;
    private let m_heapF: array<Float>;
    private let m_startNode: Int32;
    private let m_goalNode: Int32;
    private let m_goalPos: Vector4;
    private let m_expanded: Int32;

    public static func Get(gi: GameInstance) -> ref<GRWalkRoutes> {
        return GameInstance.GetScriptableSystemsContainer(gi).Get(n"GangRetaliation.GRWalkRoutes") as GRWalkRoutes;
    }

    private func Now() -> Float {
        return EngineTime.ToFloat(GameInstance.GetSimTime(this.GetGameInstance()));
    }

    private func Log(msg: String) {
        GRDebugLog(this.GetGameInstance(), "Ruta acera: " + msg, "Spawner");
    }

    private func Load() -> Bool {
        while !this.m_loaded {
            this.LoadStep();
        }
        return this.m_nodeCount > 0;
    }

    private static func GroupName(group: Int32) -> String {
        switch group {
            case 0: return "walkNode";
            case 1: return "walkAdj";
            case 2: return "walkEdge";
            case 3: return "walkComp";
            case 4: return "walkCell";
            case 5: return "walkCellNode";
        }
        return "";
    }

    // One block of the walk graph; then where each node's links and each edge's points start; then the last checks.
    private func LoadStep() {
        if this.m_loaded {
            return;
        }
        if this.m_loadGroup < 6 {
            let name: String = GRWalkRoutes.GroupName(this.m_loadGroup);
            let blocks: Int32 = TweakDBInterface.GetInt(TDBID.Create("GRLanes." + name + "Blocks"), 0);
            if this.m_loadBlock >= blocks {
                this.m_loadBlock = 0;
                this.m_loadGroup += 1;
                return;
            }
            let part: array<Float> = TweakDBInterface.GetFloatArray(TDBID.Create("GRLanes." + name + "_" + IntToString(this.m_loadBlock)));
            this.m_loadBlock += 1;
            if this.m_loadGroup == 0 {
                for v in part {
                    ArrayPush(this.m_nodes, v);
                }
            } else if this.m_loadGroup == 1 {
                for v in part {
                    ArrayPush(this.m_adj, v);
                }
            } else if this.m_loadGroup == 2 {
                for v in part {
                    ArrayPush(this.m_edges, v);
                }
            } else if this.m_loadGroup == 3 {
                for v in part {
                    ArrayPush(this.m_comp, Cast<Int32>(v));
                }
            } else if this.m_loadGroup == 4 {
                for v in part {
                    ArrayPush(this.m_cell, Cast<Int32>(v));
                }
            } else {
                for v in part {
                    ArrayPush(this.m_cellNode, Cast<Int32>(v));
                }
            }
            return;
        }
        let nodeCount: Int32 = ArraySize(this.m_nodes) / 3;
        let edgeCount: Int32 = TweakDBInterface.GetInt(t"GRLanes.walkEdgeCount", 0);
        if this.m_loadGroup == 6 {
            this.m_loadGroup = 7;
            let o: Int32 = 0;
            while o < ArraySize(this.m_adj) {
                ArrayPush(this.m_adjOff, o);
                o += 1 + 2 * Cast<Int32>(this.m_adj[o]);
            }
            return;
        }
        if this.m_loadGroup == 7 {
            this.m_loadGroup = 8;
            let o: Int32 = 0;
            while o + 3 < ArraySize(this.m_edges) {
                ArrayPush(this.m_edgeOff, o);
                o += 4 + 3 * Cast<Int32>(this.m_edges[o + 3]);
            }
            return;
        }
        this.m_loaded = true;
        if nodeCount == 0 || nodeCount != TweakDBInterface.GetInt(t"GRLanes.walkNodeCount", -1) {
            this.Log("sin datos de aceras (lanes.yaml viejo o sin TweakXL)");
            return;
        }
        this.m_cols = TweakDBInterface.GetInt(t"GRLanes.gridCols", 0);
        this.m_rows = TweakDBInterface.GetInt(t"GRLanes.gridRows", 0);
        this.m_cellSize = Cast<Float>(TweakDBInterface.GetInt(t"GRLanes.gridCell", 50));
        this.m_minX = Cast<Float>(TweakDBInterface.GetInt(t"GRLanes.gridMinX", 0));
        this.m_minY = Cast<Float>(TweakDBInterface.GetInt(t"GRLanes.gridMinY", 0));
        if ArraySize(this.m_adjOff) != nodeCount || ArraySize(this.m_edgeOff) != edgeCount || ArraySize(this.m_comp) != nodeCount
            || this.m_cols == 0 || ArraySize(this.m_cell) != this.m_cols * this.m_rows + 1 || ArraySize(this.m_cellNode) != nodeCount {
            this.Log("datos de aceras incompletos (" + IntToString(ArraySize(this.m_adjOff)) + "/" + IntToString(nodeCount) + " nodos, " + IntToString(ArraySize(this.m_edgeOff)) + "/"
                + IntToString(edgeCount) + " tramos, " + IntToString(ArraySize(this.m_cell)) + " cuadros)");
            return;
        }
        ArrayResize(this.m_seen, nodeCount);
        ArrayResize(this.m_closed, nodeCount);
        ArrayResize(this.m_g, nodeCount);
        ArrayResize(this.m_came, nodeCount);
        ArrayResize(this.m_cameEdge, nodeCount);
        this.m_nodeCount = nodeCount;
        this.Log("aceras cargadas: " + IntToString(nodeCount) + " nodos, " + IntToString(edgeCount) + " tramos");
    }

    private func NodePos(n: Int32) -> Vector4 {
        let o: Int32 = n * 3;
        return new Vector4(this.m_nodes[o], this.m_nodes[o + 1], this.m_nodes[o + 2], 1.0);
    }

    // Closest node by flat distance plus 3x the height difference (so the street below beats a walkway above).
    // comp >= 0 limits it to one connected piece.
    // The score is never below the flat distance, so once the best one is within the radius searched, no node outside
    // it can win.
    private func NearestNode(p: Vector4, comp: Int32) -> Int32 {
        let radius: Float = 50.0;
        while true {
            let r: Float = radius + 1.0;
            let x0: Int32 = Max(0, FloorF((p.X - r - this.m_minX) / this.m_cellSize));
            let x1: Int32 = Min(this.m_cols - 1, FloorF((p.X + r - this.m_minX) / this.m_cellSize));
            let y0: Int32 = Max(0, FloorF((p.Y - r - this.m_minY) / this.m_cellSize));
            let y1: Int32 = Min(this.m_rows - 1, FloorF((p.Y + r - this.m_minY) / this.m_cellSize));
            let best: Int32 = -1;
            let bestScore: Float = 0.0;
            let y: Int32 = y0;
            while y <= y1 {
                let x: Int32 = x0;
                while x <= x1 {
                    let square: Int32 = y * this.m_cols + x;
                    let k: Int32 = this.m_cell[square];
                    let end: Int32 = this.m_cell[square + 1];
                    while k < end {
                        let n: Int32 = this.m_cellNode[k];
                        if comp < 0 || this.m_comp[n] == comp {
                            let o: Int32 = n * 3;
                            let dx: Float = this.m_nodes[o] - p.X;
                            let dy: Float = this.m_nodes[o + 1] - p.Y;
                            let score: Float = SqrtF(dx * dx + dy * dy) + 3.0 * AbsF(this.m_nodes[o + 2] - p.Z);
                            if best < 0 || score < bestScore || (score == bestScore && n < best) {
                                best = n;
                                bestScore = score;
                            }
                        }
                        k += 1;
                    }
                    x += 1;
                }
                y += 1;
            }
            if (best >= 0 && bestScore <= radius) || radius > 30000.0 {
                return best;
            }
            radius *= 3.0;
        }
        return -1;
    }

    // ---- public API ----

    // Walk `id` to `dest` along sidewalks. delay = seconds before the first step (the scared test panics first).
    public func StartRoute(id: EntityID, dest: Vector4, move: moveMovementType, scared: Bool, delay: Float, tag: String) -> Bool {
        if !EntityID.IsDefined(id) {
            return false;
        }
        this.Stop(id);
        let now: Float = this.Now();
        let w: ref<GRRouteWalker> = new GRRouteWalker();
        w.id = id;
        w.dest = dest;
        w.move = move;
        w.scared = scared;
        w.tag = tag;
        w.state = 0;
        w.startAt = now + delay;
        w.began = now;
        w.lastLog = now;
        ArrayPush(this.m_walkers, w);
        return true;
    }

    // 2026-12-11 (drive test 19:09: the Nemesis walked 40 m straight, his escort took a 67 m sidewalk loop and they split):
    // an escort walks the leader's route once it's planned (plans its own only if the leader has no route).
    public func FollowRoute(id: EntityID, leader: EntityID, move: moveMovementType, tag: String) -> Bool {
        if !this.StartRoute(id, Vector4.EmptyVector(), move, false, 0.0, tag) {
            return false;
        }
        let w: ref<GRRouteWalker> = this.m_walkers[ArraySize(this.m_walkers) - 1];
        w.hasLeader = true;
        w.leader = leader;
        return true;
    }

    public func Stop(id: EntityID) {
        let i: Int32 = ArraySize(this.m_walkers) - 1;
        while i >= 0 {
            if this.m_walkers[i].id == id {
                ArrayErase(this.m_walkers, i);
            }
            i -= 1;
        }
        if this.m_planning && this.m_planId == id {
            this.m_planning = false;
        }
    }

    public func IsWalking(id: EntityID) -> Bool {
        for w in this.m_walkers {
            if w.id == id {
                return true;
            }
        }
        return false;
    }

    public func Tick() {
        this.LoadStep();
        if ArraySize(this.m_walkers) == 0 {
            return;
        }
        let now: Float = this.Now();
        if now == this.m_lastTickAt { // paused: game time hasn't moved
            return;
        }
        this.m_lastTickAt = now;
        let gi: GameInstance = this.GetGameInstance();
        for f in this.m_walkers {
            if f.state == 0 && f.hasLeader {
                let lead: ref<GRRouteWalker> = this.FindWalker(f.leader);
                if !IsDefined(lead) || Vector4.IsZero(lead.dest) {
                    f.hasLeader = false; // no leader route: walk on its own (needs a destination; none = dropped below)
                } else {
                    if lead.state == 1 {
                        f.dest = lead.dest;
                        f.points = lead.points;
                        f.routeLen = lead.routeLen;
                        f.idx = 0;
                        f.state = 1;
                        f.sentAt = 0.0;
                        this.Log(f.tag + ": sigue la ruta de " + lead.tag + " (" + IntToString(ArraySize(f.points)) + " tramos)");
                    }
                }
            }
        }
        if !this.m_planning {
            for w in this.m_walkers {
                if !this.m_planning && w.state == 0 && !w.hasLeader && !Vector4.IsZero(w.dest) {
                    this.BeginPlan(w);
                }
            }
        }
        let player: ref<PlayerPuppet> = GetPlayer(gi);
        let i: Int32 = ArraySize(this.m_walkers) - 1;
        while i >= 0 {
            let w: ref<GRRouteWalker> = this.m_walkers[i];
            let npc: ref<NPCPuppet> = GameInstance.FindEntityByID(gi, w.id) as NPCPuppet;
            let done: Bool = w.state == 0 && !w.hasLeader && Vector4.IsZero(w.dest);
            if done {
            } else if !IsDefined(npc) || npc.IsDead() {
                this.Log(w.tag + ": " + (IsDefined(npc) ? "murio" : "se descargo") + " en el camino");
                done = true;
            } else if GRDetection.IsNeutralized(npc) || StatusEffectSystem.ObjectHasStatusEffect(npc, t"BaseStatusEffect.Unconscious") {
                // 2026-12-11 (skirmish 22:50): a Voodoo netrunner knocked out mid-run kept getting move orders and
                // "re-calms" (Relaxed) for 24 s while lying unconscious.
                this.Log(w.tag + ": quedo fuera de combate en el camino");
                done = true;
            } else {
                if w.scared {
                    // 2026-12-11 (RedFalcon: "after the initial flee, he starts walking with his shoulders hunched, so i
                    // think fear is still assigned"): while the game's flee reaction runs it owns the NPC and ignores move
                    // orders (log: stuck on leg 2/102, drifting 4-10 m from V). So Fear only during the panic; when the
                    // run starts the reaction is ended once (also drops the hunched fear walk) and our orders drive him.
                    if now < w.startAt {
                        NPCPuppet.ChangeHighLevelState(npc, gamedataNPCHighLevelState.Fear);
                    } else {
                        if !w.calmed {
                            w.calmed = true;
                            let reactions: ref<ReactionManagerComponent> = npc.GetStimReactionComponent();
                            if IsDefined(reactions) {
                                reactions.GRStopFlee();
                            }
                            NPCPuppet.ChangeHighLevelState(npc, gamedataNPCHighLevelState.Relaxed);
                            w.sentAt = 0.0;
                            this.Log(w.tag + ": fin del panico, deja la reaccion de huida y corre la ruta");
                        }
                    }
                    if IsDefined(player) && IsDefined(npc.GetAttitudeAgent()) && IsDefined(player.GetAttitudeAgent()) {
                        npc.GetAttitudeAgent().SetAttitudeTowards(player.GetAttitudeAgent(), EAIAttitude.AIA_Neutral);
                    }
                }
                if w.state == 1 && now >= w.startAt {
                    done = this.Follow(w, npc, player, now);
                }
            }
            if done {
                if this.m_planning && this.m_planId == w.id {
                    this.m_planning = false;
                }
                ArrayErase(this.m_walkers, i);
            }
            i -= 1;
        }
    }

    // ---- planning ----

    // Called from init.lua every frame while a route is being planned. False once there is nothing left to do.
    public func PlanFrame() -> Bool {
        if this.m_planning {
            this.StepPlan(350);
        }
        return this.m_planning;
    }

    public func IsPlanning() -> Bool {
        return this.m_planning;
    }

    private func BeginPlan(w: ref<GRRouteWalker>) {
        let npc: ref<GameObject> = GameInstance.FindEntityByID(this.GetGameInstance(), w.id) as GameObject;
        if !IsDefined(npc) {
            return; // Tick drops it
        }
        let pos: Vector4 = npc.GetWorldPosition();
        let straight: Float = Vector4.Distance2D(pos, w.dest);
        if straight < 60.0 {
            this.Straight(w, pos, "cerca, menos de 60 m");
            return;
        }
        if !this.Load() {
            this.Straight(w, pos, "sin datos de aceras");
            return;
        }
        let start: Int32 = this.NearestNode(pos, -1);
        let startGap: Float = start >= 0 ? Vector4.Distance2D(pos, this.NodePos(start)) : 9999.0;
        if start < 0 || startGap > 80.0 {
            this.Straight(w, pos, "sin acera a menos de 80 m");
            return;
        }
        let goal: Int32 = this.NearestNode(w.dest, this.m_comp[start]);
        let goalGap: Float = Vector4.Distance2D(this.NodePos(goal), w.dest);
        if goal == start || goalGap > straight - 20.0 {
            this.Straight(w, pos, "la acera no acerca (acera final a " + IntToString(Cast<Int32>(goalGap)) + " m del destino)");
            return;
        }
        this.m_stamp += 1;
        ArrayClear(this.m_heapN);
        ArrayClear(this.m_heapF);
        this.m_startNode = start;
        this.m_goalNode = goal;
        this.m_goalPos = this.NodePos(goal);
        this.m_expanded = 0;
        this.m_g[start] = 0.0;
        this.m_seen[start] = this.m_stamp;
        this.m_came[start] = -1;
        this.m_cameEdge[start] = -1;
        this.HeapPush(start, Vector4.Distance(this.NodePos(start), this.m_goalPos));
        this.m_planning = true;
        this.m_planId = w.id;
    }

    private func StepPlan(budget: Int32) {
        let w: ref<GRRouteWalker> = this.PlanWalker();
        if !IsDefined(w) {
            this.m_planning = false;
            return;
        }
        let steps: Int32 = 0;
        while steps < budget {
            steps += 1;
            if ArraySize(this.m_heapN) == 0 {
                this.m_planning = false;
                let npc: ref<GameObject> = GameInstance.FindEntityByID(this.GetGameInstance(), w.id) as GameObject;
                this.Straight(w, IsDefined(npc) ? npc.GetWorldPosition() : w.dest, "sin camino por acera (" + IntToString(this.m_expanded) + " nodos probados)");
                return;
            }
            let u: Int32 = this.HeapPop();
            if this.m_closed[u] != this.m_stamp {
                this.m_closed[u] = this.m_stamp;
                this.m_expanded += 1;
                if u == this.m_goalNode {
                    this.m_planning = false;
                    this.FinishPlan(w);
                    return;
                }
                let off: Int32 = this.m_adjOff[u];
                let deg: Int32 = Cast<Int32>(this.m_adj[off]);
                let j: Int32 = 0;
                while j < deg {
                    let v: Int32 = Cast<Int32>(this.m_adj[off + 1 + 2 * j]);
                    let e: Int32 = Cast<Int32>(this.m_adj[off + 2 + 2 * j]);
                    if this.m_closed[v] != this.m_stamp {
                        let ng: Float = this.m_g[u] + this.m_edges[this.m_edgeOff[e] + 2];
                        if this.m_seen[v] != this.m_stamp || ng < this.m_g[v] {
                            this.m_seen[v] = this.m_stamp;
                            this.m_g[v] = ng;
                            this.m_came[v] = u;
                            this.m_cameEdge[v] = e;
                            this.HeapPush(v, ng + Vector4.Distance(this.NodePos(v), this.m_goalPos));
                        }
                    }
                    j += 1;
                }
            }
        }
    }

    private func FindWalker(id: EntityID) -> ref<GRRouteWalker> {
        for w in this.m_walkers {
            if w.id == id {
                return w;
            }
        }
        return null;
    }

    private func PlanWalker() -> ref<GRRouteWalker> {
        for w in this.m_walkers {
            if w.id == this.m_planId {
                return w;
            }
        }
        return null;
    }

    private func FinishPlan(w: ref<GRRouteWalker>) {
        let chain: array<Int32>;
        let n: Int32 = this.m_goalNode;
        while n >= 0 && ArraySize(chain) <= this.m_nodeCount {
            ArrayPush(chain, n);
            n = n == this.m_startNode ? -1 : this.m_came[n];
        }
        // full line: start node -> each edge's inner points in walking direction -> goal node
        let raw: array<Vector4>;
        let i: Int32 = ArraySize(chain) - 1;
        while i >= 0 {
            let node: Int32 = chain[i];
            ArrayPush(raw, this.NodePos(node));
            if i > 0 {
                let e: Int32 = this.m_cameEdge[chain[i - 1]];
                let off: Int32 = this.m_edgeOff[e];
                let cnt: Int32 = Cast<Int32>(this.m_edges[off + 3]);
                let forward: Bool = Cast<Int32>(this.m_edges[off]) == node;
                let j: Int32 = 0;
                while j < cnt {
                    let jj: Int32 = forward ? j : cnt - 1 - j;
                    let p: Int32 = off + 4 + 3 * jj;
                    ArrayPush(raw, new Vector4(this.m_edges[p], this.m_edges[p + 1], this.m_edges[p + 2], 1.0));
                    j += 1;
                }
            }
            i -= 1;
        }
        // legs: keep a point every ~20 m and at every real corner (> 35 deg), so corners aren't cut across the road
        ArrayClear(w.points);
        ArrayPush(w.points, raw[0]);
        let acc: Float = 0.0;
        let k: Int32 = 1;
        let last: Int32 = ArraySize(raw) - 1;
        while k < last {
            acc += Vector4.Distance(raw[k], raw[k - 1]);
            let inDir: Vector4 = raw[k] - raw[k - 1];
            inDir.Z = 0.0;
            let outDir: Vector4 = raw[k + 1] - raw[k];
            outDir.Z = 0.0;
            let turn: Float = (Vector4.Length(inDir) > 0.1 && Vector4.Length(outDir) > 0.1) ? Vector4.GetAngleBetween(inDir, outDir) : 0.0;
            if acc >= 20.0 || (turn > 35.0 && acc >= 4.0) {
                ArrayPush(w.points, raw[k]);
                acc = 0.0;
            }
            k += 1;
        }
        if last > 0 {
            ArrayPush(w.points, raw[last]);
        }
        if Vector4.Distance2D(raw[last], w.dest) > 3.0 {
            ArrayPush(w.points, w.dest);
        }
        w.routeLen = this.m_g[this.m_goalNode];
        w.idx = 0;
        w.state = 1;
        w.sentAt = 0.0;
        let npc: ref<GameObject> = GameInstance.FindEntityByID(this.GetGameInstance(), w.id) as GameObject;
        let straight: Float = IsDefined(npc) ? Vector4.Distance2D(npc.GetWorldPosition(), w.dest) : 0.0;
        // Offline check of the baked graph: most routes are ~1.25x the straight line, a few go 4-6x round a gap in the
        // game's sidewalk data. Those aren't worth walking.
        if IsDefined(npc) && w.routeLen > 3.0 * straight + 100.0 {
            this.Straight(w, npc.GetWorldPosition(), "la ruta por acera daba " + IntToString(Cast<Int32>(w.routeLen)) + " m, demasiado rodeo");
            return;
        }
        let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
        if IsDefined(npc) && this.RoutePassesV(w, npc.GetWorldPosition(), player) {
            w.awayPos = w.turnBacks < 4 ? GRAwayFrom(npc, player, 40.0) : Vector4.EmptyVector();
            if Vector4.IsZero(w.awayPos) {
                this.Straight(w, npc.GetWorldPosition(), "la acera pasa por V"); // the target itself is never past V
                return;
            }
            w.turnBacks += 1;
            w.awayUntil = this.Now() + 5.0;
            this.Log(w.tag + ": la ruta empieza hacia V (a " + IntToString(Cast<Int32>(Vector4.Distance2D(npc.GetWorldPosition(), player.GetWorldPosition())))
                + " m), corre antes lejos de V (" + IntToString(w.turnBacks) + "/4)");
            return;
        }
        this.Log(w.tag + ": ruta de " + IntToString(Cast<Int32>(w.routeLen)) + " m por acera (en linea recta " + IntToString(Cast<Int32>(straight)) + " m), "
            + IntToString(ArraySize(w.points)) + " tramos, " + IntToString(this.m_expanded) + " nodos probados, acera final a "
            + IntToString(Cast<Int32>(Vector4.Distance2D(raw[last], w.dest))) + " m del destino");
    }

    // No usable sidewalk route: the move order aims at the target itself, re-sent every 3 s; the game's pathfinder
    // finds the walkable way (a far order covers ~150 m, dev walk test). 2026-12-11 (RedFalcon, Badlands: "the nemesis
    // didnt run away"): this used to be 100 m legs along the straight line - out there a leg point on a slope / rock is
    // unreachable, the order fails and he stood still (Fritz Occident #402, stuck on legs 1-2, 1-24 m from V).
    // 2026-12-29: a far target without a path made the game teleport him there. GRMoveTo now sends him to reachable ground
    // up to 60 m off toward the target instead, again every 3 s.
    private func Straight(w: ref<GRRouteWalker>, from: Vector4, why: String) {
        ArrayClear(w.points);
        let total: Float = Vector4.Distance2D(from, w.dest);
        ArrayPush(w.points, w.dest);
        w.routeLen = total;
        w.idx = 0;
        w.state = 1;
        w.sentAt = 0.0;
        this.Log(w.tag + ": va en linea recta " + IntToString(Cast<Int32>(total)) + " m (" + why + ")");
    }

    private func HeapPush(n: Int32, f: Float) {
        ArrayPush(this.m_heapN, n);
        ArrayPush(this.m_heapF, f);
        let i: Int32 = ArraySize(this.m_heapN) - 1;
        while i > 0 {
            let p: Int32 = (i - 1) / 2;
            if this.m_heapF[p] <= this.m_heapF[i] {
                return;
            }
            let tn: Int32 = this.m_heapN[p];
            let tf: Float = this.m_heapF[p];
            this.m_heapN[p] = this.m_heapN[i];
            this.m_heapF[p] = this.m_heapF[i];
            this.m_heapN[i] = tn;
            this.m_heapF[i] = tf;
            i = p;
        }
    }

    private func HeapPop() -> Int32 {
        let top: Int32 = this.m_heapN[0];
        let last: Int32 = ArraySize(this.m_heapN) - 1;
        this.m_heapN[0] = this.m_heapN[last];
        this.m_heapF[0] = this.m_heapF[last];
        ArrayResize(this.m_heapN, last);
        ArrayResize(this.m_heapF, last);
        let i: Int32 = 0;
        while true {
            let l: Int32 = 2 * i + 1;
            if l >= last {
                return top;
            }
            let r: Int32 = l + 1;
            let c: Int32 = (r < last && this.m_heapF[r] < this.m_heapF[l]) ? r : l;
            if this.m_heapF[i] <= this.m_heapF[c] {
                return top;
            }
            let tn: Int32 = this.m_heapN[c];
            let tf: Float = this.m_heapF[c];
            this.m_heapN[c] = this.m_heapN[i];
            this.m_heapF[c] = this.m_heapF[i];
            this.m_heapN[i] = tn;
            this.m_heapF[i] = tf;
            i = c;
        }
        return top;
    }

    // ---- walking ----

    // 2026-12-29 (RedFalcon: "he ran a little ways away stopped, ran towards me, stopped again then ran away", #649): the
    // nearest sidewalk was back past V. True when the first 100 m of the route come within 25 m of V and 3 m closer than now.
    private func RoutePassesV(w: ref<GRRouteWalker>, from: Vector4, player: ref<PlayerPuppet>) -> Bool {
        if !IsDefined(player) || !StrBeginsWith(w.tag, "Huida") {
            return false;
        }
        let vPos: Vector4 = player.GetWorldPosition();
        let limit: Float = MinF(Vector4.Distance2D(from, vPos) - 3.0, 25.0);
        // 2026-12-29 (Dottie Granger #656, 3 m from V, brushed past him): right next to V "3 m closer" can't happen, so
        // within 10 m the first 10 m of the route must not lead to V's side.
        let away: Vector4 = from - vPos;
        away.Z = 0.0;
        let pointBlank: Bool = Vector4.Length(away) < 10.0;
        let a: Vector4 = from;
        let walked: Float = 0.0;
        for b in w.points {
            let len: Float = Vector4.Distance2D(a, b);
            let steps: Int32 = Max(1, Cast<Int32>(len / 4.0));
            let k: Int32 = 1;
            while k <= steps {
                let t: Float = Cast<Float>(k) / Cast<Float>(steps);
                if walked + len * t > 100.0 {
                    return false;
                }
                let spot: Vector4 = a + (b - a) * t;
                if Vector4.Distance2D(spot, vPos) < limit {
                    return true;
                }
                if pointBlank && walked + len * t <= 10.0 && Vector4.Dot2D(spot - from, away) < 0.0 {
                    return true;
                }
                k += 1;
            }
            walked += len;
            a = b;
        }
        return false;
    }

    // Our order goes out again on the next tick (GRDetection, after calming a runner who was searching for V).
    public func Resend(id: EntityID) {
        let w: ref<GRRouteWalker> = this.FindWalker(id);
        if IsDefined(w) {
            w.sentAt = 0.0;
        }
    }

    // 2026-12-29 (RedFalcon: "he ran a short distance and then limped back until i turned around", Bubba Jennings #649,
    // 11 m -> 0.5 m from V in 14 s): something else moves the runner (the game's search for V, or Combat Evolved sending
    // a disarmed enemy to a gun) and our move order loses. Measured on the runner's own movement, so V chasing him doesn't
    // count. 3 m closer to V within 25 m of V = every move order is cancelled, he's calmed and runs away from V for 5 s;
    // then the route is planned again from there. At most 4 times.
    private func TurnedBack(w: ref<GRRouteWalker>, npc: ref<NPCPuppet>, player: ref<PlayerPuppet>, pos: Vector4, now: Float) -> Bool {
        if w.turnBacks >= 4 || !IsDefined(player) || !StrBeginsWith(w.tag, "Huida") {
            return false;
        }
        if w.turnAt == 0.0 {
            w.turnAt = now;
            w.turnPos = pos;
            return false;
        }
        if now - w.turnAt < 1.0 {
            return false;
        }
        let vPos: Vector4 = player.GetWorldPosition();
        let near: Float = Vector4.Distance2D(pos, vPos);
        let closed: Float = Vector4.Distance2D(w.turnPos, vPos) - near;
        w.turnAt = now;
        w.turnPos = pos;
        if closed < 0.3 || near > 25.0 {
            w.turnRun = 0.0;
            return false;
        }
        w.turnRun += closed;
        if w.turnRun < 3.0 {
            return false;
        }
        w.turnRun = 0.0;
        w.turnBacks += 1;
        let ai: ref<AIHumanComponent> = npc.GetAIControllerComponent();
        let orders: Int32 = IsDefined(ai) ? ai.GetActiveCommandsCount() : -1;
        if IsDefined(ai) {
            ai.CancelOrInterruptCommand(n"AIMoveToCommand", true, false);
        }
        let diag: String = "";
        let det: ref<GRDetection> = GRDetection.Get(this.GetGameInstance());
        if IsDefined(det) {
            diag = det.ReCalmFleer(npc, player);
        }
        w.awayPos = GRAwayFrom(npc, player, 40.0);
        w.awayUntil = Vector4.IsZero(w.awayPos) ? 0.0 : now + 5.0;
        w.sentAt = 0.0;
        this.Log(w.tag + ": volvia hacia V (a " + IntToString(Cast<Int32>(near)) + " m), se cancela su orden y corre lejos de V ("
            + IntToString(w.turnBacks) + "/4) | antes: " + diag + ", ordenes activas " + IntToString(orders));
        return true;
    }

    // 2026-12-29 (ambush #685, RedFalcon: "one of the scavs ran off but then just kept going back and forth"): with no walkable
    // way to the next point GRMoveTo picks reachable ground toward it, anew every 3 s from wherever he is, so he paced up and
    // down, always moving. 12 s without getting 3 m closer (25 s if there is a way, it may wind) = he runs to one fixed
    // point away from V for up to 20 s and the route is planned again from there.
    private func NoProgress(w: ref<GRRouteWalker>, npc: ref<NPCPuppet>, player: ref<PlayerPuppet>, pos: Vector4, now: Float) -> Bool {
        let left: Float = Vector4.Distance2D(pos, w.points[w.idx]);
        if w.legBestAt == 0.0 || w.legIdx != w.idx || left < w.legBest - 3.0 {
            w.legIdx = w.idx;
            w.legBest = left;
            w.legBestAt = now;
            return false;
        }
        let stuck: Float = now - w.legBestAt;
        if stuck < 12.0 || !IsDefined(player) {
            return false;
        }
        let gi: GameInstance = this.GetGameInstance();
        if stuck < 25.0 && GRCanWalk(gi, pos, w.points[w.idx]) {
            return false;
        }
        w.legBestAt = 0.0;
        let away: Vector4 = GRAwayFrom(npc, player, 150.0);
        if Vector4.IsZero(away) || !GRCanWalk(gi, pos, away) {
            this.Log(w.tag + ": no avanza en el tramo " + IntToString(w.idx + 1) + " y no hay a donde alejarse");
            return false;
        }
        w.awayPos = away;
        w.awayUntil = now + 20.0;
        w.sentAt = 0.0;
        this.Log(w.tag + ": no avanza en el tramo " + IntToString(w.idx + 1) + " (faltan " + IntToString(Cast<Int32>(left)) + " m), se aleja de V "
            + IntToString(Cast<Int32>(Vector4.Distance2D(pos, away))) + " m y busca otra ruta");
        return true;
    }

    // Returns true when the walk is over (arrived or gave up).
    private func Follow(w: ref<GRRouteWalker>, npc: ref<NPCPuppet>, player: ref<PlayerPuppet>, now: Float) -> Bool {
        let pos: Vector4 = npc.GetWorldPosition();
        let last: Int32 = ArraySize(w.points) - 1;
        if last < 0 {
            return true;
        }
        this.TurnedBack(w, npc, player, pos, now);
        if w.awayUntil > 0.0 {
            if now < w.awayUntil && Vector4.Distance2D(pos, w.awayPos) > 3.0 {
                if w.sentAt == 0.0 || now - w.sentAt >= 3.0 {
                    GRMoveTo(npc, w.awayPos, w.move, 1.0);
                    w.sentAt = now;
                }
                return false;
            }
            w.awayUntil = 0.0;
            w.legBestAt = 0.0;
            w.sampleAt = 0.0;
            w.stillSince = 0.0;
            w.state = 0; // planned again from here on the next tick
            return false;
        }
        let ahead: Float = 3.5;
        if Equals(w.move, moveMovementType.Sprint) {
            ahead = 8.0;
        } else {
            if Equals(w.move, moveMovementType.Run) {
                ahead = 6.0;
            }
        }
        if w.idx == last && Vector4.Distance2D(pos, w.points[last]) <= 3.0 {
            this.Log(w.tag + ": LLEGO en " + IntToString(Cast<Int32>(now - w.began)) + " s (" + IntToString(Cast<Int32>(w.routeLen)) + " m de ruta)");
            return true;
        }
        let send: Bool = w.sentAt == 0.0;
        // hand over to the next leg a little before reaching this one, so the walker doesn't stop at each point
        while w.idx < last && Vector4.Distance2D(pos, w.points[w.idx]) < ahead {
            w.idx += 1;
            send = true;
        }
        if this.NoProgress(w, npc, player, pos, now) {
            return false;
        }
        if w.sampleAt == 0.0 {
            w.samplePos = pos;
            w.sampleAt = now;
        } else {
            if now - w.sampleAt >= 2.0 {
                let moved: Float = Vector4.Distance2D(pos, w.samplePos);
                w.samplePos = pos;
                w.sampleAt = now;
                if moved < 1.0 {
                    if w.stillSince == 0.0 {
                        w.stillSince = now;
                    }
                } else {
                    w.stillSince = 0.0;
                }
            }
        }
        let still: Float = w.stillSince == 0.0 ? 0.0 : now - w.stillSince;
        if still >= 6.0 {
            if w.skips >= 4 {
                this.Log(w.tag + ": SE RINDE, atascado en el tramo " + IntToString(w.idx + 1) + "/" + IntToString(last + 1) + " a "
                    + IntToString(Cast<Int32>(Vector4.Distance2D(pos, w.dest))) + " m del destino");
                return true;
            }
            w.skips += 1;
            w.stillSince = now;
            if w.idx < last {
                w.idx += 1;
            }
            send = true;
            // 2026-12-11: a stuck fleer is calmed down again (GRDetection.ReCalmFleer) and her state goes in the log.
            let recalm: String = "";
            if StrBeginsWith(w.tag, "Huida") {
                let det: ref<GRDetection> = GRDetection.Get(this.GetGameInstance());
                if IsDefined(det) {
                    recalm = " | se calma de nuevo, antes: " + det.ReCalmFleer(npc, player);
                }
            }
            this.Log(w.tag + ": parado 6 s, salta al tramo " + IntToString(w.idx + 1) + "/" + IntToString(last + 1) + " (salto " + IntToString(w.skips) + ")" + recalm);
        }
        // re-sent every 3 s too: a fear reaction or the ambient AI can drop the move order
        if send || now - w.sentAt >= 3.0 {
            GRMoveTo(npc, w.points[w.idx], w.move, w.idx == last ? 2.0 : 1.0);
            w.sentAt = now;
        }
        if now - w.lastLog >= 5.0 {
            w.lastLog = now;
            let left: Float = Vector4.Distance2D(pos, w.points[w.idx]);
            let k: Int32 = w.idx;
            while k < last {
                left += Vector4.Distance2D(w.points[k], w.points[k + 1]);
                k += 1;
            }
            this.Log(w.tag + ": tramo " + IntToString(w.idx + 1) + "/" + IntToString(last + 1) + ", faltan " + IntToString(Cast<Int32>(left)) + " m, a "
                + (IsDefined(player) ? IntToString(Cast<Int32>(Vector4.Distance2D(pos, player.GetWorldPosition()))) : "?") + " m de V"
                + (still > 0.0 ? ", parado " + IntToString(Cast<Int32>(still)) + " s" : ""));
        }
        return false;
    }
}
