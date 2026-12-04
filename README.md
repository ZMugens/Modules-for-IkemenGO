STAGE AMBIENT SOUND GLOBAL - Ikemen GO Nightly / Dev 2026 / by ZMugens

SIMPLIFIED CONFIGURATION:
* The module works on ALL stages.
* It automatically looks for "StageName.snd" alongside "StageName.def".
* It always uses the [Begin Action 5000] animation from the .def file.
* It automatically reads the frames, durations, and Loopstart from Action 5000.
* You only need to register the frames and the .snd indices in EVENTS.
* Sounds from this module are stopped when a round ends.

EXAMPLE:
stages/KOF_Aqueduct.def -> stages/KOF_Aqueduct.snd
stages/KOF_Stadium.def  -> stages/KOF_Stadium.snd

IMPORTANT:
The group/number indices must exist in EACH .snd file.
The frame counter acts as a parallel timeline. The engine does not provide
a documented function to query the current internal frame of the background (BG).

