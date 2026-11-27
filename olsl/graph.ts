// Copyright (C) 2026 AHMADALIPARR
// SPDX-License-Identifier: AGPL-3.0-only

// graph.ts -- the graph kernels: strongly connected components
// (Tarjan), condensed DAG, deterministic topological order (Kahn,
// lowest index first), fitness consistency, and the spectral search
// (perturbation, gradient ascent, candidate-space contraction).
// All computation is on the typed arrays from graph-data.ts (the
// raw OWL values). Nothing is baked in: the SCCs, the condensed DAG,
// the order and the search results are computed here, in WASM.
//
// The spectral search (the OLSL search procedure, defined here):
//   state: each candidate has fitness F and a spectral coordinate
//     (gamma, phase) starting at its seed.
//   score(c) = F_c - LAMBDA * (|dGamma| + |dPhase|), LAMBDA = 0.5,
//     where d is the drift of the coordinate from its seed.
//   each epoch: perturb every surviving coordinate by a deterministic
//     offset (zeta seed: the zeta zeros; sobol seed: a 2-D Sobol
//     sequence), then take one gradient-ascent step on the score
//     (the gradient of -LAMBDA*|d| is -LAMBDA*sign(d), so the step
//     pulls the coordinate back toward its seed), with a step size
//     that decays per epoch. Then contract: drop the candidates
//     below the median score. Deterministic: same input, same output.

import { ADJACENCY, FITNESS, RECOMPUTED_F, SCORE_RESIDUAL, SEED_MATRIX, SEED_TABLE, CANDIDATE_IDS, REPORTED_VERDICTS } from "./graph-data";

export const N_CAND: i32 = 16;
export const N_FIT: i32 = 7;

// --- Tarjan SCC (recursive; 16 nodes) ---
let tarjanIndex: i32 = 0;
let tarjanStack: Array<i32> = new Array<i32>();
let tarjanOnStack: Array<bool> = new Array<bool>(N_CAND);
let tarjanIdx: Array<i32> = new Array<i32>(N_CAND);
let tarjanLow: Array<i32> = new Array<i32>(N_CAND);
let tarjanComps: Array<Array<i32>> = new Array<Array<i32>>();

function tarjanStrongconnect(v: i32): void {
  tarjanIdx[v] = tarjanIndex;
  tarjanLow[v] = tarjanIndex;
  tarjanIndex++;
  tarjanStack.push(v);
  tarjanOnStack[v] = true;
  for (let w = 0; w < N_CAND; w++) {
    if (ADJACENCY[v][w] == 0) continue;
    if (tarjanIdx[w] < 0) {
      tarjanStrongconnect(w);
      tarjanLow[v] = tarjanLow[v] < tarjanLow[w] ? tarjanLow[v] : tarjanLow[w];
    } else if (tarjanOnStack[w]) {
      tarjanLow[v] = tarjanLow[v] < tarjanIdx[w] ? tarjanLow[v] : tarjanIdx[w];
    }
  }
  if (tarjanLow[v] == tarjanIdx[v]) {
    const comp = new Array<i32>();
    let w = -1;
    while (w != v) {
      w = tarjanStack.pop();
      tarjanOnStack[w] = false;
      comp.push(w);
    }
    tarjanComps.push(comp);
  }
}

export function scc(): Array<Array<i32>> {
  tarjanIndex = 0;
  tarjanStack = new Array<i32>();
  tarjanComps = new Array<Array<i32>>();
  for (let i = 0; i < N_CAND; i++) {
    tarjanOnStack[i] = false;
    tarjanIdx[i] = -1;
    tarjanLow[i] = -1;
  }
  for (let v = 0; v < N_CAND; v++) {
    if (tarjanIdx[v] < 0) tarjanStrongconnect(v);
  }
  // Deterministic order: sort components by their lowest member.
  tarjanComps.sort((a, b) => {
    let ma = a[0];
    for (let i = 1; i < a.length; i++) if (a[i] < ma) ma = a[i];
    let mb = b[0];
    for (let i = 1; i < b.length; i++) if (b[i] < mb) mb = b[i];
    return ma - mb;
  });
  return tarjanComps;
}

// Component id per candidate, from the SCCs.
export function componentOf(comps: Array<Array<i32>>): Array<i32> {
  const out = new Array<i32>(N_CAND);
  for (let c = 0; c < comps.length; c++) {
    for (let i = 0; i < comps[c].length; i++) out[comps[c][i]] = c;
  }
  return out;
}

// Condensed DAG adjacency (component x component), edges between
// distinct components only. Self-loops and intra-component edges
// are dropped: that is what makes it a DAG.
export function condensedDag(comps: Array<Array<i32>>): Array<Array<i32>> {
  const n = comps.length;
  const compOf = componentOf(comps);
  const dag = new Array<Array<i32>>(n);
  for (let i = 0; i < n; i++) {
    dag[i] = new Array<i32>(n);
    for (let j = 0; j < n; j++) dag[i][j] = 0;
  }
  for (let a = 0; a < N_CAND; a++) {
    for (let b = 0; b < N_CAND; b++) {
      if (ADJACENCY[a][b] == 0) continue;
      const ca = compOf[a];
      const cb = compOf[b];
      if (ca != cb) dag[ca][cb] = 1;
    }
  }
  return dag;
}

// Kahn topological order over the condensed DAG. Deterministic:
// at every step the lowest-index available component is taken.
export function topoOrder(dag: Array<Array<i32>>): Array<i32> {
  const n = dag.length;
  const indeg = new Array<i32>(n);
  for (let i = 0; i < n; i++) indeg[i] = 0;
  for (let i = 0; i < n; i++) {
    for (let j = 0; j < n; j++) if (dag[i][j] == 1) indeg[j]++;
  }
  const order = new Array<i32>();
  const used = new Array<bool>(n);
  for (let i = 0; i < n; i++) used[i] = false;
  for (let k = 0; k < n; k++) {
    let pick = -1;
    for (let i = 0; i < n; i++) {
      if (!used[i] && indeg[i] == 0) { pick = i; break; }
    }
    if (pick < 0) break; // cycle: no order exists
    used[pick] = true;
    order.push(pick);
    for (let j = 0; j < n; j++) if (dag[pick][j] == 1) indeg[j]--;
  }
  return order;
}

// --- fitness consistency (the OWL's own claims) ---
export function fitnessInRange(): bool {
  for (let i = 0; i < N_CAND; i++) {
    for (let j = 0; j < N_FIT; j++) {
      const v = FITNESS[i][j];
      if (v < 0.0 || v > 1.0) return false;
    }
  }
  return true;
}
// The OWL stores F rounded to 6 decimals, so F is the 6-decimal
// rounding of recomputedF: the difference is at most 5e-7.
export function fitnessMatchesRecomputed(): bool {
  for (let i = 0; i < N_CAND; i++) {
    const d = FITNESS[i][6] - RECOMPUTED_F[i];
    if (d < -1e-6 || d > 1e-6) return false;
  }
  return true;
}
// The OWL's score residual is exactly F minus recomputedF, the
// 6-decimal rounding residual, so it is consistent and within 5e-7.
export function residualsZero(): bool {
  for (let i = 0; i < N_CAND; i++) {
    const r = SCORE_RESIDUAL[i];
    if (r < -5e-7 || r > 5e-7) return false;
    const d = r - (FITNESS[i][6] - RECOMPUTED_F[i]);
    if (d < -1e-12 || d > 1e-12) return false;
  }
  return true;
}

// --- Sobol sequence (2-D, Gray code) ---
// Dimension 1 is the Van der Corput sequence in base 2.
// Dimension 2 uses the primitive polynomial x^2 + x + 1 with the
// standard initial direction numbers v1 = 1/2, v2 = 3/4.
class Sobol {
  v1: Array<u32> = new Array<u32>(32);
  v2: Array<u32> = new Array<u32>(32);
  x1: u32 = 0;
  x2: u32 = 0;
  n: u32 = 0;
  constructor() {
    for (let j = 0; j < 32; j++) this.v1[j] = <u32>(1 << (31 - j));
    this.v2[0] = 0x80000000;
    this.v2[1] = 0xC0000000;
    for (let j = 2; j < 32; j++) {
      this.v2[j] = (this.v2[j - 1] >> 1) ^ this.v2[j - 2] ^ (this.v2[j - 2] >> 2);
    }
  }
  // Next point in [0,1)^2.
  next(): StaticArray<f64> {
    this.n++;
    // Index of the lowest set bit of n (Gray code).
    let c: u32 = 0;
    let m = this.n;
    while ((m & 1) == 0) { m >>= 1; c++; }
    this.x1 ^= this.v1[c];
    this.x2 ^= this.v2[c];
    const d = 4294967296.0;
    return [f64(this.x1) / d, f64(this.x2) / d];
  }
}

// --- the spectral search ---
export const SEARCH_LAMBDA: f64 = 0.5;
export const SEARCH_STEP0: f64 = 0.25;
export const SEARCH_ETA0: f64 = 0.1;

export class SearchEpoch {
  epoch: i32;
  alive: i32;
  best: i32;
  bestScore: f64;
  constructor(epoch: i32, alive: i32, best: i32, bestScore: f64) {
    this.epoch = epoch; this.alive = alive; this.best = best; this.bestScore = bestScore;
  }
}

export class SearchResult {
  seed: string;
  epochs: Array<SearchEpoch> = new Array<SearchEpoch>();
  survivors: Array<i32> = new Array<i32>();
  best: i32 = -1;
  bestScore: f64 = -1.0;
  constructor(seed: string) { this.seed = seed; }
}

function sign(x: f64): f64 {
  if (x > 0.0) return 1.0;
  if (x < 0.0) return -1.0;
  return 0.0;
}

// Run the search for `epochs` epochs from the named seed.
// seed "zeta" draws perturbation offsets from the zeta zeros;
// seed "sobol" draws them from the 2-D Sobol sequence.
export function search(seed: string, epochs: i32): SearchResult {
  const res = new SearchResult(seed);
  const sobol = new Sobol();
  // State per candidate: current coordinate + alive flag.
  const gamma = new Array<f64>(N_CAND);
  const phase = new Array<f64>(N_CAND);
  const alive = new Array<bool>(N_CAND);
  for (let i = 0; i < N_CAND; i++) {
    gamma[i] = SEED_MATRIX[i][0];
    phase[i] = SEED_MATRIX[i][1];
    alive[i] = true;
  }
  let aliveCount = N_CAND;
  for (let e = 0; e < epochs; e++) {
    const step = SEARCH_STEP0 / (1.0 + f64(e));
    const eta = SEARCH_ETA0 / (1.0 + f64(e));
    // Perturb, then one gradient-ascent step on the score.
    for (let i = 0; i < N_CAND; i++) {
      if (!alive[i]) continue;
      let og: f64;
      let op: f64;
      if (seed == "sobol") {
        const p = sobol.next();
        og = (p[0] - 0.5) * step;
        op = (p[1] - 0.5) * step;
      } else {
        const z = SEED_TABLE[(e + i) % 10];
        og = (z[0] - 14.1347251417) * 0.01 * step;
        op = z[1] * step;
      }
      gamma[i] += og;
      phase[i] += op;
      // Gradient ascent on score = F - LAMBDA*(|dG| + |dP|):
      // the gradient is -LAMBDA*sign(d), so step back toward the seed.
      const dG = gamma[i] - SEED_MATRIX[i][0];
      const dP = phase[i] - SEED_MATRIX[i][1];
      gamma[i] -= eta * SEARCH_LAMBDA * sign(dG);
      phase[i] -= eta * SEARCH_LAMBDA * sign(dP);
    }
    // Score every survivor.
    const scores = new Array<f64>(N_CAND);
    let best = -1;
    let bestScore = -1.0;
    for (let i = 0; i < N_CAND; i++) {
      if (!alive[i]) { scores[i] = -1.0; continue; }
      const dG = gamma[i] - SEED_MATRIX[i][0];
      const dP = phase[i] - SEED_MATRIX[i][1];
      const drift = (dG < 0.0 ? -dG : dG) + (dP < 0.0 ? -dP : dP);
      scores[i] = FITNESS[i][6] - SEARCH_LAMBDA * drift;
      if (scores[i] > bestScore) { bestScore = scores[i]; best = i; }
    }
    // Contract: drop the survivors below the median score.
    const live = new Array<f64>();
    for (let i = 0; i < N_CAND; i++) if (alive[i]) live.push(scores[i]);
    live.sort();
    const median = live[live.length >> 1];
    let dropped = 0;
    for (let i = 0; i < N_CAND; i++) {
      if (alive[i] && scores[i] < median) { alive[i] = false; dropped++; }
    }
    aliveCount -= dropped;
    res.epochs.push(new SearchEpoch(e + 1, aliveCount, best, bestScore));
    if (aliveCount <= 1) break;
  }
  for (let i = 0; i < N_CAND; i++) if (alive[i]) res.survivors.push(i);
  res.best = res.epochs.length > 0 ? res.epochs[res.epochs.length - 1].best : -1;
  res.bestScore = res.epochs.length > 0 ? res.epochs[res.epochs.length - 1].bestScore : -1.0;
  return res;
}

// --- DOT output ---
// Every graph is generated from the runtime state above, never from
// a stored picture. Node labels carry the real values.

function dotHeader(name: string): string {
  return "digraph " + name + " {\n  rankdir=LR;\n  node [shape=box, fontname=\"monospace\"];\n  edge [fontname=\"monospace\"];\n";
}

export function dotDag(): string {
  let s = dotHeader("dependency_dag");
  s += "  label=\"Semantic dependency DAG (reportedDependsOn)\";\n";
  for (let i = 0; i < N_CAND; i++) {
    s += "  \"" + CANDIDATE_IDS[i] + "\" [label=\"" + CANDIDATE_IDS[i] + "\\n" + REPORTED_VERDICTS[i] + "\"];\n";
  }
  for (let a = 0; a < N_CAND; a++) {
    for (let b = 0; b < N_CAND; b++) {
      if (ADJACENCY[a][b] == 1) {
        s += "  \"" + CANDIDATE_IDS[a] + "\" -> \"" + CANDIDATE_IDS[b] + "\";\n";
      }
    }
  }
  return s + "}\n";
}

export function dotScc(comps: Array<Array<i32>>): string {
  let s = dotHeader("scc");
  s += "  label=\"Strongly connected components\";\n";
  for (let c = 0; c < comps.length; c++) {
    const comp = comps[c];
    if (comp.length > 1) {
      s += "  subgraph cluster_c" + c.toString() + " {\n    label=\"cycle " + c.toString() + "\";\n    style=filled; color=\"#ffe0e0\";\n";
      for (let i = 0; i < comp.length; i++) {
        s += "    \"" + CANDIDATE_IDS[comp[i]] + "\";\n";
      }
      s += "  }\n";
    } else {
      s += "  \"" + CANDIDATE_IDS[comp[0]] + "\";\n";
    }
  }
  for (let a = 0; a < N_CAND; a++) {
    for (let b = 0; b < N_CAND; b++) {
      if (ADJACENCY[a][b] == 1) {
        s += "  \"" + CANDIDATE_IDS[a] + "\" -> \"" + CANDIDATE_IDS[b] + "\";\n";
      }
    }
  }
  return s + "}\n";
}

export function dotTensor(): string {
  let s = dotHeader("tensors");
  s += "  label=\"Tensor relationships\";\n";
  s += "  \"adjacency_16x16\" [label=\"adjacency\\n16 x 16\"];\n";
  s += "  \"fitness_16x7\" [label=\"fitness\\n16 x 7\"];\n";
  s += "  \"seeds_16x4\" [label=\"spectral seeds\\n16 x 4\"];\n";
  s += "  \"zeros_10\" [label=\"zeta zeros\\n10 x f64\"];\n";
  s += "  \"adjacency_16x16\" -> \"fitness_16x7\" [label=\"candidate index\"];\n";
  s += "  \"seeds_16x4\" -> \"fitness_16x7\" [label=\"candidate index\"];\n";
  s += "  \"zeros_10\" -> \"seeds_16x4\" [label=\"seedIndex\"];\n";
  for (let i = 0; i < N_CAND; i++) {
    const f = FITNESS[i][6];
    s += "  \"" + CANDIDATE_IDS[i] + "\" [label=\"" + CANDIDATE_IDS[i] + "\\nF=" + f.toString() + "\"];\n";
    s += "  \"fitness_16x7\" -> \"" + CANDIDATE_IDS[i] + "\" [style=dotted];\n";
  }
  return s + "}\n";
}

export function dotSearch(res: SearchResult): string {
  let s = dotHeader("search_" + res.seed);
  s += "  label=\"Spectral search trajectory (" + res.seed + ")\";\n";
  let prev = "";
  for (let k = 0; k < res.epochs.length; k++) {
    const ep = res.epochs[k];
    const name = "e" + ep.epoch.toString();
    s += "  \"" + name + "\" [label=\"epoch " + ep.epoch.toString() + "\\nalive " + ep.alive.toString() + "\\nbest " + CANDIDATE_IDS[ep.best] + "\\n" + ep.bestScore.toString() + "\"];\n";
    if (prev != "") s += "  \"" + prev + "\" -> \"" + name + "\";\n";
    prev = name;
  }
  return s + "}\n";
}

export function dotContraction(zeta: SearchResult, sobol: SearchResult): string {
  let s = dotHeader("contraction");
  s += "  label=\"Search-space contraction\";\n";
  s += "  \"start\" [label=\"16 candidates\"];\n";
  let prevZ = "start";
  for (let k = 0; k < zeta.epochs.length; k++) {
    const ep = zeta.epochs[k];
    const name = "zeta_" + ep.epoch.toString();
    s += "  \"" + name + "\" [label=\"zeta e" + ep.epoch.toString() + ": " + ep.alive.toString() + "\"];\n";
    s += "  \"" + prevZ + "\" -> \"" + name + "\" [label=\"zeta\"];\n";
    prevZ = name;
  }
  let prevS = "start";
  for (let k = 0; k < sobol.epochs.length; k++) {
    const ep = sobol.epochs[k];
    const name = "sobol_" + ep.epoch.toString();
    s += "  \"" + name + "\" [label=\"sobol e" + ep.epoch.toString() + ": " + ep.alive.toString() + "\"];\n";
    s += "  \"" + prevS + "\" -> \"" + name + "\" [label=\"sobol\"];\n";
    prevS = name;
  }
  return s + "}\n";
}

export function dotOracle(verified: Array<i32>, unresolved: Array<i32>): string {
  let s = dotHeader("oracle_verdicts");
  s += "  label=\"Oracle verdicts (reported vs independently verified)\";\n";
  for (let i = 0; i < N_CAND; i++) {
    const v = verified.includes(i) ? "VERIFIED" : "NOT_VERIFIED";
    s += "  \"" + CANDIDATE_IDS[i] + "\" [label=\"" + CANDIDATE_IDS[i] + "\\nreported " + REPORTED_VERDICTS[i] + "\\n" + v + "\"];\n";
  }
  return s + "}\n";
}

export function dotJit(program: string): string {
  let s = dotHeader("jit_flow");
  s += "  label=\"JIT instruction flow (IR nodes)\";\n";
  const lines = program.split("\n");
  let prev = "";
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i];
    if (line.length == 0) continue;
    const name = "n" + i.toString();
    s += "  \"" + name + "\" [label=\"" + line.replace("\"", "'") + "\"];\n";
    if (prev != "") s += "  \"" + prev + "\" -> \"" + name + "\";\n";
    prev = name;
  }
  return s + "}\n";
}
