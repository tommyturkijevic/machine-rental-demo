# Recorded walkthrough

    demorun/run.sh

Chrome opens, signs in to Agent Manager, and shows a title card that stands still for 15 seconds: start your screen recording then. The demo plays by itself, about 8 minutes, with notes on screen. Every run starts from fresh example data, and the agents answer live.

| Part | What it shows |
|---|---|
| 1 | One portal, many roles; sign-in with ThunderID |
| 2 | Erik asks the booking assistant in Swedish and sends the request himself |
| 3 | The quote agent drafts, Johan edits and sends, Anna accepts |
| 4 | A booking over the credit limit waits for the branch manager |
| 5 | The route planner proposes, Peter dispatches, Karim sees his day |
| 6 | Damage after a return: the agent proposes a charge, Peter lowers it and issues the invoice |
| 7 | Service that is due, and the customer's costs |
| 8 | One agent ID all the way: a refused attempt (403) and the trace in Agent Manager |
| 9 | The evaluators' scores for the booking assistant, and the **Suspend** switch |

The Suspend switch is an instant kill switch for one agent. The walkthrough points at it and explains it. **It never clicks it.**

The scores are real and new: after part 2 the script starts `infra/amp/setup.sh evaluate nordvik-booking-assistant`, which scores Erik's conversation while the demo goes on. If it is not ready in part 9, the script waits up to a minute and then shows the scores so far.

| Setting | Meaning |
|---|---|
| `DEMO_SPEED=1.25` | Higher is slower |
| `DEMO_START_HOLD=15`, `DEMO_HOLD=5` | Still seconds on the first and last card |
| `DEMO_WIDTH=1920` | Width of the window |
| `DEMO_PARTS=5,8` | Only these parts |
| `DEMO_RESET=0` | Keep the data as it is |
| `DEMO_HEADLESS=1 DEMO_SHOTS=<folder>` | Rehearsal without a window, with a picture of every note |

YouTube chapters are written to `youtube-chapters.txt`. If your video starts earlier than the title card, give the time at which the card "Part 1" appears: `node demorun/chapters.mjs 0:52`.
