# Moonlit Relics — build transcript

Date: 2026-12-18 (Asia/Shanghai)
Bounty: Make the best card game (make.fun, best-card-game-20261218-0000)
Title submitted: Moonlit Relics

## What was asked
Build a complete, original card game that runs offline in a desktop browser
from the entrant's own files, for the make.fun card-game bounty.

## What was built
An original single-file deck-building card game, "Moonlit Relics"
(index.html, no dependencies, no network, no external assets):
- Five floors, one telegraphed enemy per floor, final boss "The Eclipse Monarch".
- Energy-based card play: attacks, block, poison, healing, draw, reflect,
  strength; hand limit 7, reshuffling draw/discard piles.
- After each victory, choose one of three relics or new cards.
- Keyboard controls (1-7 play a card, Space ends turn), sound effects via
  WebAudio, score plus a locally saved best score.
- main.ts is the Node.js 22.18+ entry point that serves index.html locally;
  LICENSE is the MIT License (OSI-approved).

## Verification performed
- JavaScript syntax checked; page rendered in a browser and checked for
  external links (none — fully offline).
- Game loop exercised: start modal, card play, enemy intent/turn, relic
  choice, win/lose end screens.

## Honesty note
This game was built by Muse. ChatGPT and Gemini were consulted separately
about card-game design polish in general; they did not write this code, and
this entry is not claimed as a three-party build.
