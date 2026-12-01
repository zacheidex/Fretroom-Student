"""Teacher behavior must change exercises, never the evidence or uncertainty safeguards."""
from pathlib import Path
import copy,io,json,sys,tempfile,unittest
from unittest.mock import patch
ROOT=Path(__file__).resolve().parents[1];sys.path.insert(0,str(ROOT/'Tools'))
import classical_coach as coach
class Teachers(unittest.TestCase):
 def setUp(self):self.facts={'status':'analyzed','duration':24,'recording':{},'timing':{'estimated_bpm':84},'melody':{'status':'recognized'},'moments':[],'summary':'Opening recognized.'}
 def test_profiles_differ_without_changing_facts(self):
  original=copy.deepcopy(self.facts);steps=[]
  for teacher in coach.TEACHERS:
   result=coach.practice_feedback(self.facts,'',teacher=teacher)
   self.assertEqual(result['teacher_id'],teacher);self.assertTrue(result['simulated']);steps.append(result['practice'][1])
  self.assertEqual(len(set(steps)),4);self.assertEqual(self.facts,original)
 def test_uncertain_input_does_not_get_fabricated_teacher_diagnosis(self):
  for teacher in coach.TEACHERS:
   with patch.object(coach,'urlopen',side_effect=AssertionError('No AI for silence')):
    result=coach.practice_feedback({'status':'too_quiet','summary':'Too quiet.','melody':{},'timing':None},'test',teacher=teacher)
   self.assertIn('phone',result['practice'][0]);self.assertEqual(result['source'],'local')
 def test_real_request_selects_profile_and_identical_evidence(self):
  payloads=[]
  class Response:
   def __enter__(self):return self
   def __exit__(self,*args):pass
   def read(self):return json.dumps({'output':[{'content':[{'type':'output_text','text':json.dumps({'headline':'Try two bars','observation':'Opening recognized.','practice':['Listen.','Play.','Record.'],'caveat':'Check by ear.'})}]}],'usage':{}}).encode()
  def capture(req,**kwargs):payloads.append(json.loads(req.data));return Response()
  with tempfile.TemporaryDirectory() as folder,patch.object(coach,'ROOT',Path(folder)),patch.object(coach,'urlopen',side_effect=capture):
   for teacher in coach.TEACHERS:self.assertEqual(coach.practice_feedback(self.facts,'test',teacher=teacher)['teacher_id'],teacher)
  self.assertEqual(len({p['input'] for p in payloads}),1)
  self.assertEqual(len({p['instructions'] for p in payloads}),4)
  self.assertTrue(all(p['store'] is False for p in payloads))
 def test_batch_uses_one_call_and_labels_every_teacher(self):
  ids = list(coach.TEACHERS)
  responses = {t:{"headline": t, "observation":"Opening recognized.",
                   "practice":["Listen.","Play.","Record."],"caveat":"Check by ear."} for t in ids}
  def reply(req, **kwargs):
   payload = json.loads(req.data)
   self.assertEqual(payload["text"]["format"]["schema"]["required"], ids)
   body = {"output":[{"content":[{"type":"output_text","text":json.dumps(responses)}]}],"usage":{}}
   return io.BytesIO(json.dumps(body).encode())
  with tempfile.TemporaryDirectory() as directory, patch.object(coach,"ROOT",Path(directory)), patch.object(coach,"urlopen",side_effect=reply) as api:
   result = coach.faculty_feedback(self.facts, "test", ids)
   api.assert_called_once()
   self.assertEqual([result[t]["teacher_id"] for t in ids], ids)
   self.assertTrue(all(result[t]["source"] == "openai" for t in ids))
   del responses["sora"]
   fallback = coach.faculty_feedback(self.facts, "test", ids)
   self.assertEqual(set(fallback), set(ids))
   self.assertTrue(all(r["source"] == "local" and r["availability"] for r in fallback.values()))

if __name__=='__main__':unittest.main(verbosity=2)
