Fretroom for iPhone and iPad

Open GuitarTeacherTwin.xcodeproj in Xcode 26.3 or newer on a Mac.
Choose the GuitarTeacherTwin scheme and an iPhone simulator, then Run.
For a physical iPhone, select your development team in Signing & Capabilities
and use a bundle identifier available to that team. The deployment target is
iOS 17 or later.

Open Studio, choose the Student workspace, then Spanish Romance practice room.
The example opens with a 24-second guitar performance and four prepared teacher
reviews. Tap a timestamp to replay a passage. Practice includes P–I–M–A
arpeggios, tremolo with an optional metronome, and a tuner. Tap Record to make
a take, or Import audio to bring in an existing performance.

Recordings and timing feedback work on-device. To request the full melody and
timing analysis for a new take, enter your studio host's link under Private
review server. Then tap Review with all teachers for that take. The opening
30 seconds go to the selected studio. The portable app ships with an empty
server address. The original faculty are simulated teaching profiles.

To distribute an installable beta, archive and sign the project on a Mac and
use your team's usual TestFlight process. This source package was assembled
on Linux. Native compilation, signing and iPhone testing are pending.

The self-contained StudentRoom.html is already bundled in the project.
No Python, Node, API key or download step is needed to build the iOS client.
Audio attribution is in GuitarTeacherTwin/AudioResources/AudioCredits.txt.

To edit the shared practice interface, use StudentRoom/ and the HTML, CSS and
JavaScript in Android/app/src/main/assets/. From the Fretroom iOS directory,
run python3 Tools/build-student-room.py to refresh the bundled HTML before
rebuilding in Xcode.
