# Fretroom — Guitar Teacher Twin

**English** · [简体中文](#fretroom-吉他数字分身教师)

Fretroom is a classical guitar practice room with a simulated teacher. Record a passage, replay a marked moment, and get an exercise that uses your lesson notes. The student studio works offline on Android and in the portable practice room. The Apple course library also supports assignments prepared by a teacher.

<img src="Design/student-studio.png" width="240" alt="Fretroom student studio with the classical teacher, lesson notes and recording controls">

A connected studio automatically reviews the first 30 seconds of each new take. A local Qwen teacher can run on the studio GPU, or the studio can send the audio to GPT-Realtime-2.1. For longer recordings, **Review full take · local AI** checks up to five minutes on the studio computer. Jun summarizes melody, pulse and tone and gives a playing score when enough score beats can be compared. Jump to individual corrections or a matched bar. Each drill includes setup, string and fret directions, and an audible example. The optional Spanish Romance comparison follows the minor section, including takes that begin partway through. Both examples include saved AI feedback for offline use. [Listening tests and model comparison](Verification/LISTENING.md)

**Classical teaching twin.** Jun Park coaches melody, tone and pulse. Under **Lesson notes**, select a focus or import notes from a lesson. Jun can assign nine interactive drills, including barre, relaxed reach, P–I–M–A, ringing notes and steady pulse. The practice room listens to plucks, checks single-note targets in isolation and offers a metronome. A written lesson cue is optional and goes only to the studio’s local teacher.

## Student demo

The release includes the signed Android APK and the iOS Xcode project. [Download the apps](https://github.com/zacheidex/Fretroom-Student/releases/latest).

- **Android.** Open **Studio**. Record a take for an automatic review of its opening, or try the Spanish Romance examples. In **Lesson notes**, paste text or import a UTF-8 .txt or .md file and tap **Save notes**. A focus, bar range, tempo, or explicit “Exercise:” can change the plan. [Android instructions](Android/README.md)
- **iPhone and iPad.** Build on a Mac with Xcode and select **Guitar practice room** in the Student workspace. Installing on an iPhone requires Apple signing. [iOS instructions](StudentRoom/IOS-README.txt)
- **Laptop or projector.** Download the self-contained practice room, then open the file in a modern browser. It includes the classical teacher and two example recordings. [Download the student room](https://raw.githubusercontent.com/zacheidex/Fretroom-Student/main/GuitarTeacherTwin/StudentRoom.html)

This student edition builds on Taozhi Chen’s GuitarTeacherTwin project. [Recording benchmark and verification](Verification/STUDENT-STUDIO.md)

## Open the app

| Device | Available version |
| --- | --- |
| iPhone, iPad | Open the [Xcode project](GuitarTeacherTwin.xcodeproj), choose the GuitarTeacherTwin scheme and a simulator, then click Run. The deployment target is iOS / iPadOS 17 or later. To run on your own device, select your own signing team. |
| Mac | On macOS 15 or later, open the Xcode project, select My Mac and run the GuitarTeacherTwin scheme. |
| Android, Windows and other devices with a browser | Open the [student classroom](GuitarTeacherTwin/BrowserPractice/index.html) in a modern browser. Practice the built-in course right away, or import a teacher's .fretroom course pack. The teacher workspace can export a self-contained classroom for an assignment. |

iPhone, iPad and Mac share one native app. The home screen switches between the **Student** and **Teacher** workspaces and reopens to the last one you chose. Both workspaces share the on-device library. The app first launches in the Student workspace in English; Settings can switch it to Simplified Chinese or Korean. In the web classroom, the language menu is at the top right. Custom course names and teachers' notes to students stay in their original language. The native app can optionally read reviews aloud with the system voice.

## Two-minute tour

1. In **Start lesson → Try a sample take**, analyze the built-in acoustic guitar recording. The third note should be D3, but the performance plays D♯3, about 264 ms late. From the review you can listen to that note alone, practice it slower, or loop only notes 2–4. The sample is not saved to your personal log.
2. In **Teachers**, choose **Maya Reyes** for the current course and listen to the same recording again. She points out the dragging note first, has you count the beat before it, then retry at 75% of the original tempo. **Jun Park** prioritizes intonation, and **Theo Brooks** analyzes relative accents on phrases whose demonstration includes dynamics. After each take, a second opinion lets you compare these critiques.
3. To try your own guitar, tap **Start listening**, or import a recording of up to 60 seconds with **Analyze an audio file**. The first note sets the downbeat, and the take ends automatically once you have played the phrase; you can also tap **Finish take** yourself. Reference demonstrations and microphone practice work offline.
4. In **Studio → Chord changes**, choose an open chord, listen to the demonstration, look at the fingering, then play along with the chord progression. Supported chords are C, G, D, Am, Em, A, E and Dm. When repeating the same chord, mute the strings between strums.

## Faculty in the original Apple course library

| Teacher | First feedback | Slow-practice tempo (% of original) |
| --- | --- | --- |
| Jun Park | Checks the played pitches and missed notes against the target, and suggests string positions | 85% |
| Maya Reyes | Finds the most off-beat pluck and measures in milliseconds how early or late it was | 75% |
| Theo Brooks | Aligns the relative accents of the demonstration and the performance, and points out which note to play lighter or heavier | 90% |
| Sora Han | Compares the direction (up or down) and number of semitones between adjacent notes. When the whole phrase is shifted, points out the correct starting note | 80% |

Try Sora's three original play-by-ear lessons in **Lessons → Courses → Echoes by ear**. She has students listen first, hum, then play by ear. Students can reveal the note hints at any time.

## A real teacher's workflow, from lesson prep to collecting assignments

1. On the home screen, switch to **Teacher → Record or import**. Tap **Start capture** and play 2–32 single notes, or tap **Use an audio file** to import up to 60 seconds of audio. If you don't have a guitar at hand, tap **Try editing a sample phrase** to try lesson prep.
2. Preview the **Original recording** and the **Detected notes**, and trim the phrase with **First note / Last note**. Tap a note to correct its pitch by hand, or restore the detected value. Fill in the phrase name, reference tempo and teaching cue. To let students hear the original tone, check **Include original audio with the lesson**, then tap **Save to lessons**.
3. Add the demonstration you just saved to an existing course or a new one. You can also arrange courses from **Teacher → Courses**. Each course can set its teacher, lesson order, follow-the-notes or listen-and-echo style, a mastery target of 65%–100%, assignment notes and a sequence of 2–16 chords. The app includes 4 built-in courses with 12 lessons. **Teachers → Create twin** lets you customize a teacher's name, teaching focus, cue and slow-practice percentage.
4. From the course details, send a `.fretroom` file with **Share assignment**, or use **Save browser classroom** to export a single HTML file that contains the classroom, the analyzer and optional original audio. On Apple devices, students open the assignment from **Studio → Open an assignment**; they can also open the HTML directly in a browser. Students can listen to the original audio at full speed, practice slowly with an adjustable-tempo note demonstration, and play along with the microphone or an existing recording.
5. In a review of a real take, tap **Return this assignment**, enter a nickname and send back a `.fretreview` file. The teacher collects it in **Teacher → Submissions → Import a student review** and sees, by course and nickname, the scores, whether the goal was met, whether play-by-ear hints were used, and the previous result at the same tempo. Received assignments are stored separately from the student's personal practice log, and opening the same file again merges it instead of adding a duplicate.
6. The student's **Progress** shows seven days of practice, a weekly goal, single-note and chord logs, and an on-device summary CSV. The classroom and progress run entirely on the device; teachers and students move work between devices by sharing files themselves. The web classroom trains and grades single notes and shows any attached chord assignment; live recognition of the eight chords, lesson prep and collecting assignments are in the native Apple app. The web microphone needs browser permission and a secure context; in a file previewer, choose to open the file in a browser.

## Pricing and pilot

Practicing, receiving courses and submitting assignments are free for students. Teachers can create one custom teacher and one original course for free, and share it with multiple students. Studio Pass is a one-time, non-consumable in-app purchase that unlocks multiple custom teachers and multiple authored courses. After a refund, existing courses and the ability to edit them are kept. The store price is the local price returned by StoreKit.

The project's US test configuration is set to **US$29.99**. Purchase, restore, reading entitlements after relaunch, and revoking access on refund are verified with Xcode's local store on a Mac. Taking real payments requires setting up the same product, its production price and App Review in App Store Connect. For the product definition, competitive basis, four-week pilot and investor demo path, see [Product and pilot design](Design/Product-and-pilot.md) (in Chinese). [Apple's guide to local in-app purchase testing](https://developer.apple.com/documentation/xcode/setting-up-storekit-testing-in-xcode)

## Audio, data and verification

- Native single-note analysis uses YIN, pluck detection and sequence alignment with costs for missed and extra notes. Concert pitch is A4 = 440 Hz; the lesson pitch tolerance is 35 cents, and the rhythm tolerance is the larger of 85 ms and 18% of a beat. The tuner also has a ±5-cent indicator. The web classroom uses the same detection window and scoring rules. [Original YIN paper](https://pubmed.ncbi.nlm.nih.gov/12002874/)
- The chord room matches eight open-chord shapes in standard tuning. The classifier needs consecutive stable frames and evidence of three chord tones, and keeps listening when its confidence is low. The dynamics teacher compares relative loudness across at least three reliably paired notes. Native reference tones use acoustic guitar samples; the web's adjustable-tempo reference uses a synthesized tone. Both can play the recording a teacher attaches to a lesson. [Sample sources and licenses](GuitarTeacherTwin/AudioResources/AudioCredits.txt)
- The practice library stores courses, teacher settings, detected notes, timing, dynamics where available, chords and reviews. Students' playing is analyzed only on the device. When a teacher chooses to save the original audio with a lesson, the trimmed demonstration is stored on the device as mono AAC and delivered with the course. The file a student returns contains scores and reviews, with a nickname the student enters.
- In Xcode 26.3, run the tests with **Product → Test**. Core tests cover the six strings, extra and missed notes, real samples, the eight chords, reading back demonstration dynamics, teacher priorities, migration of course work, assignment returns and purchase entitlements. The iPhone / iPad simulators cover the main views; the Apple local transaction lifecycle runs on a Mac. On this machine, the iOS 26.3 command-line simulator returns Code 3 when it initializes the StoreKit test service. [Apple's note on the related StoreKit Test issue](https://developer.apple.com/forums/thread/826971)
- For web audio regression tests, run `node --test Verification/browser.test.cjs`. For the local Chrome integration test, run `node Verification/browser-flow.cjs`; set `CHROME_BIN` to use a specific Chrome. The tests use HTML and course packs exported from a real classroom, and feed a known recording into the browser's MediaStream / AudioWorklet. Accuracy with a physical microphone, different guitars and ambient noise needs separate sampling on real devices.

## Teacher artwork

All four built-in teachers are original characters. Their images were generated with imagegen, and the app uses compressed JPEGs. [Jun](GuitarTeacherTwin/Assets.xcassets/TeacherPortrait.imageset/jun-studio.jpg) · [Maya](GuitarTeacherTwin/Assets.xcassets/MayaPortrait.imageset/portrait.jpg) · [Theo](GuitarTeacherTwin/Assets.xcassets/TheoPortrait.imageset/portrait.jpg) · [Sora](GuitarTeacherTwin/Assets.xcassets/SoraPortrait.imageset/portrait.jpg)

The full image-generation prompts are in **教师视觉素材与生成提示词** at the end of the Chinese section below.

---

# Fretroom 吉他数字分身教师

Fretroom 把真人老师的一段吉他示范变成可批改的作业。老师决定学生听哪一段、先改哪类错误，以及练到什么程度可以进阶。学生在手机上练，老师下次上课能看到同一位学生交过哪些练习、哪一个音程还需要一起听。

<img src="Design/teacher-desk.png" width="205" alt="iPhone 教师工作台"> <img src="Design/listening-assignment.png" width="205" alt="学生先听再弹与原声示范"> <img src="Design/sample-review.png" width="205" alt="学生第三个音的音高与落点讲评">

## 打开应用

Android 应用（无需 Apple 设备）：见 [APK 安装与构建说明](Android/README.md)。包含离线 PIMA 琶音、轮指、调音器、歌曲录音与回放。可以跟随古典吉他数字教师练习，导入课程笔记并在本机获取录音反馈及练习建议。

| 设备 | 当前提供的版本 |
| --- | --- |
| iPhone、iPad | 打开 [Xcode 工程](GuitarTeacherTwin.xcodeproj)，选择 GuitarTeacherTwin scheme 和模拟器，点击 Run。部署目标为 iOS / iPadOS 17 起。在个人真机上运行时选择自己的签名团队。 |
| Mac | 在 macOS 15 或更新版本上用 Xcode 打开工程，选择 My Mac 并运行 GuitarTeacherTwin。 |
| Android、Windows 及其他带浏览器的设备 | 用现代浏览器打开[学生课堂](GuitarTeacherTwin/BrowserPractice/index.html)，可直接练内置课程，也可导入老师的 .fretroom 课程包。教师工作区可导出独立课堂网页并随作业发给学生。 |

iPhone、iPad 和 Mac 共用一个原生 App。首页可切换 **Student** 和 **Teacher** 工作台，重新打开会回到上次选择。两个工作台共用本机资料库。首次启动为学生工作台和英文，设置可切换到简体中文或韩语。网页课堂的语言菜单在右上角。自编课程名和老师写给学生的要求保留原文。原生端可选系统语音讲评。

## 两分钟体验

1. 在 **Start lesson → Try a sample take** 分析内置的木吉他录音。第三音应该是 D3，演奏弹成了 D♯3，并晚约 264 毫秒。讲评中可以单听、慢练或只循环第 2–4 音。示例不会写入个人日志。
2. 在 **Teachers** 为当前课程选择 **Maya Reyes**，再听同一份录音。她先指出拖拍，让你数出前一拍，再以原速的 75% 重练。**Jun Park** 优先处理音准，**Theo Brooks** 会对有力度示范的乐句分析相对重音。每次练后的第二意见也可以比较这些点评。
3. 试自己的琴时点 **Start listening**，或 **Analyze an audio file** 导入最长 60 秒的录音。第一音定起拍，跟完会自动结束，也可以手动点 **Finish take**。参考示范和麦克风练习支持离线使用。
4. 在 **Studio → Chord changes** 选一个开放和弦，听示范、看指型，再按和弦进行跟练。支持 C、G、D、Am、Em、A、E、Dm。重复同一和弦时在两次扫弦之间止音。

## 四位老师怎样听同一次演奏

| 老师 | 首要反馈 | 慢练速度占原速 |
| --- | --- | --- |
| Jun Park 朴俊 | 核对目标与实弹的音高、漏音，给出弦位建议 | 85% |
| Maya Reyes 玛雅 | 找出偏拍最明显的一次拨弦，量出抢拍或拖拍的毫秒数 | 75% |
| Theo Brooks 西奥 | 对齐示范与演奏的相对重音，指出哪一下应弹轻或弹重 | 90% |
| Sora Han 韩素拉 | 比较相邻两音的上行、下行与半音数。整句平移时指出正确起音 | 80% |

在 **Lessons → Courses → Echoes by ear** 体验 Sora 的三节原创听奏课。她会让学生先听、哼唱、再凭听觉弹奏。学生随时可以展开音符提示。

## 真人老师从备课到收作业

1. 首页切换 **Teacher → Record or import**。点 **Start capture** 弹 2–32 个单音，或点 **Use an audio file** 导入最长 60 秒的音频。手边没有琴时可以点 **Try editing a sample phrase** 体验备课。
2. 试听 **Original recording** 和 **Detected notes**，用 **First note / Last note** 截取乐句。点选音符可以手动校正音高，也能恢复识别值。填写乐句名、参考速度和教学提示。想让学生听到原始音色时，勾选 **Include original audio with the lesson**，然后点 **Save to lessons**。
3. 将刚保存的示范加入一个已有课程或新建课程。也可从 **Teacher → Courses** 编排。课程可选老师、课节顺序、看谱跟练或先听再弹、65%–100% 的掌握目标、作业说明和 2–16 个和弦的顺序。内置 4 套课程、12 个课节。**Teachers → Create twin** 可自定义老师名字、教学重点、口令和慢练比例。
4. 在课程详情用 **Share assignment** 发送 `.fretroom`，或用 **Save browser classroom** 导出包含课堂、分析器和可选原声的单个 HTML 文件。学生在 Apple 端的 **Studio → Open an assignment** 打开作业，也可以直接在浏览器中打开 HTML。学生可听原速原声，用可调速的音符示范慢练，选择麦克风或现有录音跟练。
5. 在真实讲评中点 **Return this assignment**，填昵称并传回 `.fretreview`。老师在 **Teacher → Submissions → Import a student review** 收作业，按课程与昵称查看得分、达标情况、听奏提示使用记录和上次同速成绩。收到作业和学生的个人练习日志分开保存，同一文件重复打开会合并。
6. 学生的 **Progress** 包含七天练习、周目标、单音与和弦日志和本机汇总 CSV。课堂和进度均在本机运行，跨设备交付由师生主动分享文件。网页课堂训练和批改单音、展示附加和弦作业；八和弦实时识别、备课和收作业在 Apple 原生 App 中。网页麦克风需要浏览器授权及安全上下文，文件预览器中可选择用浏览器打开。

## 付费与试点

学生跟练、接收课程、提交作业免费。老师可免费创建一位自定义老师和一套原创课程，也可以分享给多个学生。Studio Pass 为一次性非消耗型内购，解锁多位自建老师和多套自编课程。退款后保留已有课程和编辑能力。商店价格读取 StoreKit 返回的本地价格。

工程内的美国测试配置为 **US$29.99**。购买、恢复购买、重启读取权益和退款撤权使用 Mac 的 Xcode 本地商店验证。正式收款需要在 App Store Connect 配置相同产品、正式价格及审核。产品定义、竞品依据、四周试点及投资人演示路径见[产品与试点设计](Design/Product-and-pilot.md)。[Apple 的本地内购测试说明](https://developer.apple.com/documentation/xcode/setting-up-storekit-testing-in-xcode)

## 音频、数据与验证

- 原生单音分析使用 YIN、拨弦检测和带漏音及多音代价的序列对齐。标准音 A4 为 440 Hz，课堂音高容差为 35 音分，节奏容差取 85 毫秒和一拍的 18% 中较大者。调音器另有 ±5 音分指示。网页使用相同的检测窗口和评分规则。[YIN 原始论文](https://pubmed.ncbi.nlm.nih.gov/12002874/)
- 和弦课堂匹配八种标准调弦下的开放指型。分类器需要连续稳定帧及三种和弦音的证据，低置信度时继续听。力度老师在至少三个可靠配对音之间比较相对响度。原生参考音使用木吉他采样，网页可调速参考音使用合成音色。两端均可播放老师随课附带的录音。[采样来源与许可](GuitarTeacherTwin/AudioResources/AudioCredits.txt)
- 练习库保存课程、老师配置、识别到的音符、时间、可用力度、和弦和讲评。学生琴声只在设备上分析。老师勾选随课保存原声时，截取的示范以单声道 AAC 存入本机，并随课程交付。学生交回的文件含成绩和讲评，昵称由学生自填。
- Xcode 26.3 的 **Product → Test** 可执行测试。核心用例覆盖六弦、多音与漏音、真实采样、八个和弦、示范力度回读、教师优先级、课程作品迁移、作业回传和购买权限。iPhone / iPad 模拟器覆盖主要视图；Apple 本地交易生命周期用 Mac 运行。iOS 26.3 的命令行模拟器在本机初始化 StoreKit 测试服务时返回 Code 3。[Apple 对相关 StoreKit Test 问题的说明](https://developer.apple.com/forums/thread/826971)
- 网页音频回归运行 `node --test Verification/browser.test.cjs`。本机 Chrome 集成测试运行 `node Verification/browser-flow.cjs`，也可用 `CHROME_BIN` 指定 Chrome。测试使用真实课堂导出的 HTML 和课程包，并把已知录音送入浏览器的 MediaStream / AudioWorklet。物理麦克风、不同琴和环境噪声的准确率需要单独的真机采样。

<details>
<summary>教师视觉素材与生成提示词</summary>

四位内置教师均为原创角色，图片由 imagegen 生成，应用内使用压缩 JPEG。[Jun](GuitarTeacherTwin/Assets.xcassets/TeacherPortrait.imageset/jun-studio.jpg) · [Maya](GuitarTeacherTwin/Assets.xcassets/MayaPortrait.imageset/portrait.jpg) · [Theo](GuitarTeacherTwin/Assets.xcassets/TheoPortrait.imageset/portrait.jpg) · [Sora](GuitarTeacherTwin/Assets.xcassets/SoraPortrait.imageset/portrait.jpg)

> Use case: photorealistic-natural. Asset type: a wide editorial photograph for the main lesson card in a Chinese guitar teacher app. Landscape 3:2. An original East Asian male guitar teacher around 32 with slightly tousled black hair, wearing a casually rolled-sleeve ivory linen shirt over a faded brown tee, seated playing a beautiful honey-coloured steel-string acoustic guitar in an intimate old recording studio. Frame from head to lap, guitar body and picking hand clearly visible. Subject and instrument concentrated in the RIGHT HALF, face near x=73%, y=27%, looking down attentively toward the guitar, calmly engaged. Left third is naturally very dark open walnut wall and shadows, ready for white UI type to be overlaid later. Warm directional late-afternoon window light from upper right, dusty olive shadows, deep forest-green and walnut studio, analog 35mm film grain, subtle halation, tactile wood, authentic candid music magazine portrait. Attractive strong side lighting, realistic hand anatomy, uncluttered. Full bleed, no text, no graphics, no logos, no border.

**Maya Reyes**

> Use case: photorealistic-natural. Full-bleed 3:2 horizontal editorial photograph for the instructor card of Fretroom, a native guitar practice app. A woman in her early thirties, Maya Reyes, with naturally wavy dark hair in a practical loose bun and an ochre work shirt, immersed in strumming a worn mahogany acoustic guitar. Warm amber light brushes her hands, face relaxed and attentive. Original fictional adult instructor. Intimate analog recording room, warm walnut acoustic panels, natural skin texture, unobtrusive background. Medium waist-up seated portrait, head near x=73%, y=25%, both hands and acoustic guitar in the right two thirds. Left third is dark and quiet for overlay type. Natural unposed candid music publication photograph, subtle 35mm grain, realistic anatomy. No text, no logo, no border.

**Theo Brooks**

> Use case: photorealistic-natural. Full-bleed 3:2 horizontal editorial photograph for the instructor card of Fretroom, a native guitar practice app. A Black British man in his forties, Theo Brooks, with short natural hair touched with grey, relaxed expression and a blue-grey overshirt. He is fingerpicking a beautiful pale spruce-top guitar while listening closely to the instrument. Soft cool window light from the right with a warm reflection from the wood. Original fictional adult instructor. Intimate analog recording room, warm walnut acoustic panels, natural skin texture, unobtrusive background. Medium waist-up seated portrait, head near x=73%, y=25%, both hands and acoustic guitar in the right two thirds. Left third is dark and quiet for overlay type. Natural unposed candid music publication photograph, subtle 35mm grain, realistic anatomy. No text, no logo, no border.

**Sora Han**

> Use case: photorealistic-natural. A landscape 3:2 original instructor portrait for the Fretroom native guitar app. An original Korean woman guitar teacher around 40 named Sora Han, shoulder-length dark wavy hair, warm, focused expression, quietly listening with head inclined as she picks a melody on a honey-brown acoustic guitar. Oxblood rust corduroy overshirt, soft gold window light on her face. Frame head, torso, picking hand and guitar. Keep her head on the RIGHT at x=74%, y=28%, guitar body lower right; the left 45% is unobtrusive shadow from a dark walnut acoustic room and muted olive wall for overlay labels. Analog 35mm magazine portrait with subtle grain, realistic fingers, natural position, cozy professional studio. No words, no typography, no logos, no graphics.

</details>
