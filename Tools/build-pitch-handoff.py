"""Adapt the user's source pitch, keeping the original master, imagery and editable text."""
import argparse
from io import BytesIO
from pathlib import Path
from tempfile import TemporaryDirectory
from PIL import Image
from pptx import Presentation
from pptx.dml.color import RGBColor
from pptx.enum.text import MSO_ANCHOR
from pptx.util import Inches, Pt

parser=argparse.ArgumentParser()
parser.add_argument("source",type=Path)
parser.add_argument("output",type=Path)
args=parser.parse_args()
root=Path(__file__).resolve().parents[1]
build=root/"Build/Presentation"
r=Presentation(args.source)
original=list(r.slides)
def edit(slide,name,content):
    shape=next(sh for sh in slide.shapes if sh.name==name)
    from copy import deepcopy
    from pptx.oxml.ns import qn
    paragraphs=shape.text_frame.paragraphs
    template=deepcopy(paragraphs[0]._p)
    frame=shape.text_frame
    for paragraph in list(frame._txBody.findall(qn("a:p"))):
        frame._txBody.remove(paragraph)
    for line in content.split("\n"):
        p=deepcopy(template)
        runs=p.findall(qn("a:r"))
        for extra in runs[1:]:p.remove(extra)
        runs[0].find(qn("a:t")).text=line
        frame._txBody.append(p)
def note(slide,body):
    slide.notes_slide.notes_text_frame.text=body
ink="132E30"; mid="586D6B"; rust="A95C34"; paper="F4F0E7"; gold="E3B99C"
def box(s,x,y,w,h,string,size,color=ink,bold=False):
    sh=s.shapes.add_textbox(Inches(x),Inches(y), Inches(w), Inches(h))
    fr=sh.text_frame;fr.word_wrap=True;fr.vertical_anchor=MSO_ANCHOR.TOP
    fr.margin_left=fr.margin_right=fr.margin_top=fr.margin_bottom=0
    for i,line in enumerate(string.split("\n")):
        p=fr.paragraphs[0] if i==0 else fr.add_paragraph()
        run=p.add_run();run.text=line;f=run.font;f.name="OpenAI Sans";f.bold=bold;f.size=Pt(size);f.color.rgb=RGBColor.from_string(color)
    return sh
def background(s,color):
    fill=s.background.fill;fill.solid();fill.fore_color.rgb=RGBColor.from_string(color)
edit(original[0],"concept-stage","Fretroom prototype · classical guitar practice")
note(original[0],"Open with the student’s question. The prototype lets a guitarist return to a specific moment between lessons. The four teachers in the demo are simulated teaching perspectives. A twin calibrated to a particular teacher is the pilot goal.")
s=original[1]
for n,t in {"slide-title":"Where does the phrase breathe?","teacher-heading":"Spanish Romance, opening","teacher-inputs":"24-second guitar recording\nTypical pluck spacing: 190 ms","target-heading":"Listen at 21.1 seconds","target":"The next detected attack arrives 629 ms later. Was that space intentional?","first-question":"Tap the timestamp and decide by ear."}.items():edit(s,n,t)
note(s,"The excerpt is performed by Alisa Gladyseva. Typical spacing is the median gap between detected attacks. At 21.08 seconds a gap of 629 milliseconds begins. A player might intend a breath, or the detector could have missed a soft attack. Invite the audience to listen before drawing a conclusion.")
s=original[2]
edit(s,"movement","Replay a marked passage")
edit(s,"sound","Record the same two bars again")
note(s,"Record the opening, choose one cue, play the phrase again, and compare the two recordings. The prototype groups feedback by tone, note accuracy, rhythm and phrasing. Tone is a guided listening check.")
profiles=r.slides.add_slide(r.slide_layouts[5]);background(profiles,ink)
box(profiles,.75,.64,12,1,"Four teachers hear the same take",34,paper,True)
portraits=[("jun","Jun Park","Pitch & clarity","Check the pitches against the opening melody."),
           ("maya","Maya Reyes","Rhythm & groove","Count three plucks per beat through two bars."),
           ("theo","Theo Brooks","Touch & phrasing","Listen for a phrase ending near 21.1 seconds."),
           ("sora","Sora Han","Melody by ear","Sing the C♯5 to B4 change, then play it.")]
src={"jun":"TeacherPortrait.imageset/jun-studio.jpg","maya":"MayaPortrait.imageset/portrait.jpg","theo":"TheoPortrait.imageset/portrait.jpg","sora":"SoraPortrait.imageset/portrait.jpg"}
with TemporaryDirectory() as tmp:
    for i,(key,name,focus,tip) in enumerate(portraits):
        x=.75+3.04*i
        im=Image.open(root/"GuitarTeacherTwin/Assets.xcassets"/src[key]).convert("RGB")
        w,h=im.size; crop=im.crop((int(w*.36),0,w,int(h*.76))); crop.thumbnail((720,440))
        dst=Path(tmp)/(key+".jpg");crop.save(dst,quality=88)
        profiles.shapes.add_picture(str(dst), Inches(x), Inches(2.06), Inches(2.72), Inches(2.13))
        box(profiles,x,4.45,2.83,.47,name,23,paper,True)
        box(profiles,x,5.02,2.83,.44,focus,15,gold,True)
        box(profiles,x,5.65,2.79,1.10,tip,17,paper)
box(profiles,.75,6.99,10,.28,"Simulated teaching profiles in the current prototype",12,"D8E0DA")
box(profiles,12.14,6.91,.55,.31,"4",13,"D8E0DA")
note(profiles,"Each profile receives the same measurements. Jun checks pitch, Maya follows subdivisions, Theo listens for phrase shape, and Sora works by ear. The original app supplies the four portraits. These profiles have not been validated as replicas of individual teachers.")
demo=r.slides.add_slide(r.slide_layouts[5]);background(demo,paper)
box(demo,.75,.64,12,.82,"A practice plan for Spanish Romance",32,ink,True)
box(demo,.76,1.54,11.7,.43,"The student can return to the same two bars on the next take.",18,mid)
# Show the plan at reading size on a projector, using the real app screen.
with Image.open(build/"room-plan.png") as screen:
    w,h=screen.size
    plan=screen.crop((round(w*.34), round(h*.215), round(w*.982), round(h*.873)))
    image=BytesIO()
    plan.save(image,format="PNG")
    image.seek(0)
    demo.shapes.add_picture(image, Inches(.75), Inches(2.25), width=Inches(7.15))
box(demo,8.22,2.52,4.17,.55,"Listen at 21.1 seconds",21,ink,True)
box(demo,8.22,3.20,4.15,1.02,"Was the longer space a breath in the phrase? Replay it and decide by ear.",19,mid)
box(demo,8.22,4.56,4.17,.55,"Try the phrase again",21,ink,True)
box(demo,8.22,5.25,4.15,1.12,"Play just the melody. Add the accompaniment and record the same two bars.",19,mid)
box(demo,.76,6.98,10.8,.3,"Example performance by Alisa Gladyseva / Alias Guitar · CC0",13,mid)
box(demo,12.14,6.91,.55,.31,"5",13,mid)
note(demo,"The screenshot shows the exercise plan generated for the 24-second Spanish Romance example. The gap starting at 21.08 seconds was 629 milliseconds, compared with typical spacing of 190 milliseconds. Ask where the guitarist intended the phrase to breathe. The student can isolate those two bars, add the accompaniment and compare the next take.")
for i in range(3,7):edit(original[i],"slide-number",str(i+3))
s=original[7]
for name,t in {"slide-title":"What the prototype can measure","prototype-core":"191 of 192 guitar plucks detected","prototype-text":"Three controlled tremolo recordings at 40, 80 and 120 BPM.\nThe detector added zero plucks with the metronome mixed in.\nPhone speakers, microphones and rooms still need player testing.","prototype-review":"The proposed pilot tests whether the feedback helps a student."}.items():edit(s,name,t)
note(s,"Android regression fixtures use recorded guitar plucks, known onset times and simulated click leakage. Counts for the three tremolo cases were 63 of 64, 64 of 64 and 64 of 64, with no extra detections. This is an engineering check. The teacher and student pilot measures learning value separately.")
# Position the two new slides immediately after the practice loop.
ids=r.slides._sldIdLst
for idx,item in enumerate(list(ids)[-2:]):
    ids.remove(item);ids.insert(3+idx,item)
r.save(args.output)
print("Wrote",len(r.slides),"slides to",args.output.name)
