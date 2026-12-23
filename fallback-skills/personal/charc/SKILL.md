---
name: charc
description: Charcuterie: make a big spread of very different options for the user to pick from, cut and riff on over rounds. Only when the user types /charc.
disable-model-invocation: true
---

`/charc` (charcuterie) lays out a spread: many options, each clearly different from the others, so the user can see the range before choosing. It works for any kind of work (models, skins, tyres, layouts, names, sounds, code approaches), usually visual. The user guides every round; you make, they choose.

## The request

The user names what to make, how many, and usually how they are made: "/charc me up 50 versions of tires for the drift-native CRX". Take the count and the method from the request. The user may also name the **spread per agent** (how many options each worker makes); the default is 5, so 50 options is 10 workers. Ask only what the request and the project leave open.

## Before making anything: the runner plan

A spread is many workers at once, and they almost always need one running program: a renderer, a game, Blender, a build, a browser. Before any worker starts, write down how they share it: one instance, a queue the workers submit jobs to, and who reads the results. The worked example is Drift's building batch (driftdev `references/building-batch.md`): many agents write scripts and submit them to one headless Blender queue, one heavy job at a time, with no extra copies of the program. Find or build the equivalent for this project, and test it with one job before dispatching the rest. Respect the machine's limits (cores, memory, battery) and any heavy-job lock the project uses.

## Dispatch: territories

Split the idea space into territories, one per worker, so the options diverge instead of clustering: e.g. for tyres, by era, by use (rally, drift, street, show), by construction, by mood. Each worker gets its territory, its count, the method, the runner plan, and the codes it may use. Workers write their options into `charc/<topic>/` in the project; images and screenshots go in scratch.

## Codes

Every option gets a code: a short prefix for the topic plus a running number (`T01`, `T02` …). Numbers keep running across rounds. A cut code is retired and never reused.

## The sheet

Show the whole spread on one sheet: a small HTML viewer in `charc/<topic>/` with every option on one grid, its code under it, plus a slideshow mode that steps through them one at a time. Make a screenshot of each option when the user asks for one. Give the user the sheet's path (or open it) when the round is ready.

## Rounds

- The user cuts by code ("cut T03 T11"), by editing the list, or in the viewer. Every cut and pick goes into `charc/<topic>/log.md`, with the round number.
- Cut options never come back, not even as near-copies.
- Each new round goes broader than the last unless the user says otherwise: new territories, bigger departures from what is already on the sheet.
- "Riff on T07" means a broad set of variations around that one; narrower only when the user asks.
- The user ends the charc. The options they pick are copied or imported from `charc/<topic>/` into the real project, the way that project takes such things.
