# CHATGPT / AI Vision snapshot

Origin: `C:\projetos\maurinsoft\CHATGPT-robotica`, branch `feat/multiarm-robotica`
(base commit `1e0128d`), repository https://github.com/marcelomaurin/CHATGPT.

`airobot_camera`, `airobot_tablecal`, `airobot_objects` and `airobot_personguard`
are new and not yet committed upstream (2026-12-22). The other files are the
units they need, from `AI`, `AI Vision`, `AI Input/AICaptureSource` and
`AI Input/AIKinect`. All are identical to that folder and use the CHATGPT
repository license (`../LICENSE`).

No camera, Kinect or MediaPipe library is included: the programs load them at
run time, when installed. Opening the Kinect moves its tilt motor.

Used by MultiArm. Change the component upstream first, then synchronize this copy.
