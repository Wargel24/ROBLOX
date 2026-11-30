import sys, json; sys.path.insert(0,'.')
import economy_sim_v2 as V, economy_sim as E, tune
cfg=json.loads(sys.argv[1])
P=V.P
P["rarity"].update(cfg.get("rarity",{}))
P["level_mult"]=cfg.get("level",P["level_mult"])
P["upgrades"]["ticket"].update(cfg.get("ticket",{}))
P["upgrades"]["flow"].update(cfg.get("flow",{}))
P["prestige_need"]=cfg.get("need",P["prestige_need"])
P["prestige_mult"]=cfg.get("pm",P["prestige_mult"])
for r,(m,c) in cfg.get("worlds",{}).items():
    P["worlds"][int(r)].update(mult=m,cost=c)
for r in P["worlds"]: E.REGIONS[r]["mult"]=P["worlds"][r]["mult"]; E.REGIONS[r]["cost"]=P["worlds"][r]["cost"]
only=cfg.get("only")
if only: E.PERSONAS={k:v for k,v in E.PERSONAS.items() if only in k}
tune.summary(cfg.get("runs",10), horizon2=cfg.get("h2",5400))
