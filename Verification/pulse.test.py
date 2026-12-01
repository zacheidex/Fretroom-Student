"""Exercise the exact Java streaming detector against known audio interventions."""
from pathlib import Path
import json,subprocess,statistics
ROOT=Path(__file__).resolve().parents[1];FIXTURES=ROOT/"Build/PulseValidation";JAVA=ROOT/"Build/Java17/bin"
subprocess.run([str(JAVA/"javac"),"-d",str(ROOT/"Build/AndroidApp/probe"),str(ROOT/"Android/app/src/main/java/com/fretroom/practice/PulseAnalyzer.java"),str(ROOT/"Android/app/src/main/java/com/fretroom/practice/TremoloMetronome.java"),str(ROOT/"Verification/PulseProbe.java")],check=True)
results=[];latencies=[]
for case in json.loads((FIXTURES/"truth.json").read_text()):
    result=json.loads(subprocess.check_output([str(JAVA/"java"),"-cp",str(ROOT/"Build/AndroidApp/probe"),"PulseProbe",str(FIXTURES/(case["name"]+".wav")),str(case["tempo"]),str(case["subdivision"])]))
    expected=case["times"];hits=result["hits"]
    if not expected:
        assert result["count"]==0,case["name"]+": false plucks in non-performance"
    else:
        # One-to-one pairing prevents two detections from both receiving credit.
        available=set(range(len(hits)));pairs=[]
        for actual in expected:
            if not available:break
            index=min(available,key=lambda i:abs(hits[i]-actual))
            if abs(hits[index]-actual)<.08:
                available.remove(index);pairs.append((actual,index))
        recall=len(pairs)/len(expected);precision=len(pairs)/max(1,len(hits))
        assert recall>=.95,(case["name"],"missed notes",recall)
        assert precision>=.97,(case["name"],"extra notes",precision)
        assert abs(result["tempo"]-case["tempo"])/case["tempo"]<.04,(case["name"],"tempo",result["tempo"])
        if case.get("uneven"):assert result["spreadMs"]>40
        else:assert result["spreadMs"]<20,(case["name"],"steady input called uneven",result["spreadMs"])
        if case.get("pause"):assert max(b-a for a,b in zip(hits,hits[1:]))>.65
        delays=[result["delivered"][index]-actual for actual,index in pairs]
        latencies+=delays
        result.update(recall=recall,precision=precision,median_processing_delay_ms=statistics.median(delays)*1000)
    result["name"]=case["name"];results.append(result)
    print("PASS",case["name"],"detected",result["count"],"tempo",result["tempo"],"variation",result["spreadMs"])
# Changing the requested tempo must not manufacture or suppress detections.
reference=next(r["hits"] for r in results if r["name"]=="pima60")
for target in [30,90,120]:
    r=json.loads(subprocess.check_output([str(JAVA/"java"),"-cp",str(ROOT/"Build/AndroidApp/probe"),"PulseProbe",str(FIXTURES/"pima60.wav"),str(target),"4"]))
    assert r["hits"]==reference,("target tempo changed detected plucks",target)
print("PASS identical audio produces identical detections at targets 30, 60, 90, 120 BPM")
summary={"cases":len(results),"median_detector_delay_ms":statistics.median(latencies)*1000,"p95_detector_delay_ms":sorted(latencies)[int(len(latencies)*.95)],"physical_input_latency_tested":False}
summary["p95_detector_delay_ms"]*=1000
(FIXTURES/"verified-results.json").write_text(json.dumps({"summary":summary,"results":results},indent=2)+"\n")
print(json.dumps(summary))
