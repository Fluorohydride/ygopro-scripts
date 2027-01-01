--Fusion check functions
Auxiliary.FCheckAdditional=nil
Auxiliary.FGoalCheckAdditional=nil

--Ritual check functions
Auxiliary.RCheckAdditional=nil
Auxiliary.RGCheckAdditional=nil

-- Checkers and classifiers always travel in pairs. A missing classifier
-- means that the corresponding check may distinguish individual cards.
Auxiliary.FCheckClassifier=nil
Auxiliary.FGoalCheckClassifier=nil
Auxiliary.RCheckClassifier=nil
Auxiliary.RGCheckClassifier=nil

local function with_checks(names,options,callback,...)
	local old={}
	for name,option in pairs(names) do
		old[name]=Auxiliary[name]
		Auxiliary[name]=options[option]
	end
	local result=table.pack(pcall(callback,...))
	for name in pairs(names) do Auxiliary[name]=old[name] end
	if not result[1] then error(result[2],0) end
	return table.unpack(result,2,result.n)
end
local fusion_checks={
	FCheckAdditional="fcheck",FCheckClassifier="fclassifier",
	FGoalCheckAdditional="fgoalcheck",FGoalCheckClassifier="fgoalclassifier",
	GCheckAdditional="gcheck"
}
local ritual_checks={
	RCheckAdditional="rcheck",RCheckClassifier="rclassifier",
	RGCheckAdditional="rgcheck",RGCheckClassifier="rgclassifier"
}
function Auxiliary.WithFusionChecks(options,callback,...)
	return with_checks(fusion_checks,options,callback,...)
end
function Auxiliary.WithRitualChecks(options,callback,...)
	return with_checks(ritual_checks,options,callback,...)
end

-- Intern a tuple of opaque Lua keys without coercing numbers or booleans.
local function refine(key,classifier,c,g)
	if not key or not classifier then return nil end
	local value=classifier(c,g)
	if value==nil then return nil end
	key[value]=key[value] or {}
	return key[value]
end

-- Remember the origin of standard additional checks, including direct calls
-- from card scripts. Never infer a classifier for an unknown callback.
local procedure_checks=setmetatable({},{__mode="k"})
function Auxiliary.RitualClassifier(rc,value)
	if rc.mat_group_check or Auxiliary.RCheckAdditional and not Auxiliary.RCheckClassifier
		or Auxiliary.RGCheckAdditional and not Auxiliary.RGCheckClassifier then return nil end
	local levels={}
	return function(c,g)
		if c:IsLocation(LOCATION_ONFIELD) then return nil end
		local lv=value(c,rc)
		if not Auxiliary.RCheckAdditional and not Auxiliary.RGCheckAdditional then return lv end
		levels[lv]=levels[lv] or {}
		local key=levels[lv]
		if Auxiliary.RCheckAdditional then key=refine(key,Auxiliary.RCheckClassifier,c,g) end
		if Auxiliary.RGCheckAdditional then key=refine(key,Auxiliary.RGCheckClassifier,c,g) end
		return key
	end
end
function Auxiliary.PendClassifier(c,g)
	return c:IsLocation(LOCATION_EXTRA)
end
function Auxiliary.GetProcedureClassifier(f,additional,args)
	if f==Auxiliary.RitualCheck and (not additional or procedure_checks[additional]==args[2]) then
		return Auxiliary.RitualClassifier(args[2],Card.GetRitualLevel)
	elseif f==Auxiliary.TRUE and procedure_checks[additional]==Auxiliary.PendClassifier then
		return Auxiliary.PendClassifier
	end
end

--Gemini Summon
function Auxiliary.IsDualState(effect)
	local c=effect:GetHandler()
	return not c:IsDisabled() and c:IsDualState()
end
function Auxiliary.IsNotDualState(effect)
	local c=effect:GetHandler()
	return c:IsDisabled() or not c:IsDualState()
end
function Auxiliary.DualNormalCondition(effect)
	local c=effect:GetHandler()
	return c:IsFaceup() and not c:IsDualState()
end
function Auxiliary.EnableDualAttribute(c)
	local e1=Effect.CreateEffect(c)
	e1:SetType(EFFECT_TYPE_SINGLE)
	e1:SetCode(EFFECT_DUAL_SUMMONABLE)
	c:RegisterEffect(e1)
	local e2=Effect.CreateEffect(c)
	e2:SetType(EFFECT_TYPE_SINGLE)
	e2:SetCode(EFFECT_ADD_TYPE)
	e2:SetProperty(EFFECT_FLAG_SINGLE_RANGE+EFFECT_FLAG_IGNORE_IMMUNE)
	e2:SetRange(LOCATION_MZONE+LOCATION_GRAVE)
	e2:SetCondition(Auxiliary.DualNormalCondition)
	e2:SetValue(TYPE_NORMAL)
	c:RegisterEffect(e2)
	local e3=e2:Clone()
	e3:SetCode(EFFECT_REMOVE_TYPE)
	e3:SetValue(TYPE_EFFECT)
	c:RegisterEffect(e3)
end

--Synchro Summon
function Auxiliary.Tuner(f,...)
	local ext_params=table.pack(...)
	return	function(target,syncard)
				return target:IsTuner(syncard) and (not f or f(target,table.unpack(ext_params,1,ext_params.n)))
			end
end
function Auxiliary.NonTuner(f,...)
	local ext_params=table.pack(...)
	return	function(target,syncard)
				return target:IsNotTuner(syncard) and (not f or f(target,table.unpack(ext_params,1,ext_params.n)))
			end
end
---Synchro monster, 1 tuner + min to max monsters
---@param c Card
---@param f1 function|nil
---@param f2 function|nil
---@param minc integer
---@param maxc? integer
function Auxiliary.AddSynchroProcedure(c,f1,f2,minc,maxc)
	if maxc==nil then maxc=c:GetLevel()-1 end
	local maxct=math.min(maxc,c:GetLevel()-1)
	local e1=Effect.CreateEffect(c)
	e1:SetDescription(1164)
	e1:SetType(EFFECT_TYPE_FIELD)
	e1:SetCode(EFFECT_SPSUMMON_PROC)
	e1:SetProperty(EFFECT_FLAG_CANNOT_DISABLE+EFFECT_FLAG_UNCOPYABLE)
	e1:SetRange(LOCATION_EXTRA)
	e1:SetCondition(Auxiliary.SynCondition(f1,f2,minc,maxct))
	e1:SetTarget(Auxiliary.SynTarget(f1,f2,minc,maxct))
	e1:SetOperation(Auxiliary.SynOperation(f1,f2,minc,maxct))
	e1:SetValue(SUMMON_TYPE_SYNCHRO)
	c:RegisterEffect(e1)
end
function Auxiliary.SynCondition(f1,f2,minct,maxct)
	return	function(e,c,smat,mg,min,max)
				if c==nil then return true end
				if c:IsType(TYPE_PENDULUM) and c:IsFaceup() then return false end
				local minc=minct
				local maxc=maxct
				if min then
					if min>minc then minc=min end
					if max<maxc then maxc=max end
					if minc>maxc then return false end
				end
				if smat and smat:IsTuner(c) and (not f1 or f1(smat)) then
					return Duel.CheckTunerMaterial(c,smat,f1,f2,minc,maxc,mg) end
				return Duel.CheckSynchroMaterial(c,f1,f2,minc,maxc,smat,mg)
			end
end
function Auxiliary.SynTarget(f1,f2,minct,maxct)
	return	function(e,tp,eg,ep,ev,re,r,rp,chk,c,smat,mg,min,max)
				local minc=minct
				local maxc=maxct
				if min then
					if min>minc then minc=min end
					if max<maxc then maxc=max end
					if minc>maxc then return false end
				end
				local g=nil
				if smat and smat:IsTuner(c) and (not f1 or f1(smat)) then
					g=Duel.SelectTunerMaterial(c:GetControler(),c,smat,f1,f2,minc,maxc,mg)
				else
					g=Duel.SelectSynchroMaterial(c:GetControler(),c,f1,f2,minc,maxc,smat,mg)
				end
				if g then
					g:KeepAlive()
					e:SetLabelObject(g)
					return true
				else return false end
			end
end
function Auxiliary.SynOperation(f1,f2,minct,maxct)
	return	function(e,tp,eg,ep,ev,re,r,rp,c,smat,mg,min,max)
				local g=e:GetLabelObject()
				c:SetMaterial(g)
				Duel.SendtoGrave(g,REASON_MATERIAL+REASON_SYNCHRO)
				g:DeleteGroup()
			end
end
--Synchro monster, 1 tuner + 1 monster
--backward compatibility
function Auxiliary.AddSynchroProcedure2(c,f1,f2)
	Auxiliary.AddSynchroProcedure(c,f1,f2,1,1)
end
---Synchro monster, f1~f3 each 1 MONSTER + f4 min to max monsters
---@param c Card
---@param f1 function|nil
---@param f2 function|nil
---@param f3 function|nil
---@param f4 function|nil
---@param minc integer
---@param maxc integer
---@param gc? function
function Auxiliary.AddSynchroMixProcedure(c,f1,f2,f3,f4,minc,maxc,gc)
	local maxct=maxc
	if maxct>c:GetLevel() then
		maxct=c:GetLevel()
		if f1 then maxct=maxct-1 end
		if f2 then maxct=maxct-1 end
		if f3 then maxct=maxct-1 end
	end
	local e1=Effect.CreateEffect(c)
	e1:SetDescription(1164)
	e1:SetType(EFFECT_TYPE_FIELD)
	e1:SetCode(EFFECT_SPSUMMON_PROC)
	e1:SetProperty(EFFECT_FLAG_CANNOT_DISABLE+EFFECT_FLAG_UNCOPYABLE)
	e1:SetRange(LOCATION_EXTRA)
	e1:SetCondition(Auxiliary.SynMixCondition(f1,f2,f3,f4,minc,maxct,gc))
	e1:SetTarget(Auxiliary.SynMixTarget(f1,f2,f3,f4,minc,maxct,gc))
	e1:SetOperation(Auxiliary.SynMixOperation(f1,f2,f3,f4,minc,maxct,gc))
	e1:SetValue(SUMMON_TYPE_SYNCHRO)
	c:RegisterEffect(e1)
end
function Auxiliary.SynMaterialFilter(c,syncard)
	return c:IsFaceupEx() and c:IsCanBeSynchroMaterial(syncard)
end
function Auxiliary.SynLimitFilter(c,f,e,syncard)
	return f and not f(e,c,syncard)
end
function Auxiliary.GetSynchroLevelFlowerCardian(c)
	return 2
end
function Auxiliary.GetMinSynchroLevel(c,syncard)
	local lv=c:GetSynchroLevel(syncard)
	local minlv=c:GetLevel()
	while lv&MAX_PARAMETER>0 do
		minlv=math.min(minlv,lv&MAX_PARAMETER)
		lv=lv>>16
	end
	return minlv
end
function Auxiliary.GetSynMaterials(tp,syncard)
	local mg=Duel.GetSynchroMaterial(tp):Filter(Auxiliary.SynMaterialFilter,nil,syncard)
	if mg:IsExists(Card.GetHandSynchro,1,nil) then
		local mg2=Duel.GetMatchingGroup(Card.IsCanBeSynchroMaterial,tp,LOCATION_HAND,0,nil,syncard)
		if mg2:GetCount()>0 then mg:Merge(mg2) end
	end
	return mg
end
function Auxiliary.SynMixCondition(f1,f2,f3,f4,minct,maxct,gc)
	return	function(e,c,smat,mg1,min,max)
				if c==nil then return true end
				if c:IsType(TYPE_PENDULUM) and c:IsFaceup() then return false end
				local minc=minct
				local maxc=maxct
				if min then
					local exct=0
					if f2 then exct=exct+1 end
					if f3 then exct=exct+1 end
					if min-exct>minc then minc=min-exct end
					if max-exct<maxc then maxc=max-exct end
					if minc>maxc then return false end
				end
				local tp=c:GetControler()
				Auxiliary.SynchroRequireState[tp]={Duel.IsPlayerAffectedByEffect(tp,EFFECT_SYNCHRO_MATERIAL_REQUIRE)}
				if smat and not smat:IsCanBeSynchroMaterial(c) then
					Auxiliary.SynchroRequireState[tp]=nil
					return false
				end
				local mg
				local mgchk=false
				local goalchk=false
				if mg1 then
					mg=mg1:Filter(Card.IsCanBeSynchroMaterial,nil,c)
					mgchk=true
					if min and min==max and #mg==#mg1 and #mg==min+1 then
						goalchk=Auxiliary.SynMixCheckGoal(tp,mg,0,0,c,Group.CreateGroup(),smat,gc,mgchk,goalchk)
						if not goalchk then
							Auxiliary.SynchroRequireState[tp]=nil
							return false
						end
					end
				else
					mg=Auxiliary.GetSynMaterials(tp,c)
				end
				if smat~=nil then mg:AddCard(smat) end
				local res=Auxiliary.SynchroRequireCheck(tp,mg)
					and mg:IsExists(Auxiliary.SynMixFilter1,1,nil,f1,f2,f3,f4,minc,maxc,c,mg,smat,gc,mgchk,goalchk)
				Auxiliary.SynchroRequireState[tp]=nil
				return res
			end
end
function Auxiliary.SynMixTarget(f1,f2,f3,f4,minct,maxct,gc)
	return	function(e,tp,eg,ep,ev,re,r,rp,chk,c,smat,mg1,min,max)
				local minc=minct
				local maxc=maxct
				if min then
					local exct=0
					if f2 then exct=exct+1 end
					if f3 then exct=exct+1 end
					if min-exct>minc then minc=min-exct end
					if max-exct<maxc then maxc=max-exct end
					if minc>maxc then return false end
				end
				Auxiliary.SynchroRequireState[tp]={Duel.IsPlayerAffectedByEffect(tp,EFFECT_SYNCHRO_MATERIAL_REQUIRE)}
				::SynMixTargetSelectStart::
				local cancel=Duel.IsSummonCancelable()
				local g=Group.CreateGroup()
				local mg
				local mgchk=false
				local goalchk=false
				if mg1 then
					mg=mg1:Filter(Card.IsCanBeSynchroMaterial,nil,c)
					mgchk=true
					if min and min==max and #mg==#mg1 and #mg==min+1 and not cancel then
						g:Merge(mg)
						g:KeepAlive()
						e:SetLabelObject(g)
						Auxiliary.SynchroRequireState[tp]=nil
						return true
					end
				else
					mg=Auxiliary.GetSynMaterials(tp,c)
				end
				if smat~=nil then mg:AddCard(smat) end
				local c1
				local c2
				local c3
				local g4=Group.CreateGroup()
				Duel.Hint(HINT_SELECTMSG,tp,HINTMSG_SMATERIAL)
				c1=mg:Filter(Auxiliary.SynMixFilter1,nil,f1,f2,f3,f4,minc,maxc,c,mg,smat,gc,mgchk,goalchk):SelectUnselect(g,tp,false,cancel,1,1)
				if not c1 then goto SynMixTargetSelectCancel end
				g:AddCard(c1)
				if f2 then
					Duel.Hint(HINT_SELECTMSG,tp,HINTMSG_SMATERIAL)
					c2=mg:Filter(Auxiliary.SynMixFilter2,g,f2,f3,f4,minc,maxc,c,mg,smat,c1,gc,mgchk,goalchk):SelectUnselect(g,tp,false,cancel,1,1)
					if not c2 then goto SynMixTargetSelectCancel end
					if g:IsContains(c2) then goto SynMixTargetSelectStart end
					g:AddCard(c2)
					if f3 then
						Duel.Hint(HINT_SELECTMSG,tp,HINTMSG_SMATERIAL)
						c3=mg:Filter(Auxiliary.SynMixFilter3,g,f3,f4,minc,maxc,c,mg,smat,c1,c2,gc,mgchk,goalchk):SelectUnselect(g,tp,false,cancel,1,1)
						if not c3 then goto SynMixTargetSelectCancel end
						if g:IsContains(c3) then goto SynMixTargetSelectStart end
						g:AddCard(c3)
					end
				end
				for i=0,maxc-1 do
					local mg2=mg:Clone()
					if f4 then
						mg2=mg2:Filter(f4,g,c,c1,c2,c3)
					else
						mg2:Sub(g)
					end
					local fulltraversal=mg:IsExists(Card.IsHasEffect,1,nil,89818984)
					local cg=mg2:Filter(Auxiliary.SynMixCheckRecursive,g4,tp,g4,mg2,i,minc,maxc,c,g,smat,gc,mgchk,goalchk,fulltraversal)
					if cg:GetCount()==0 then break end
					local finish=Auxiliary.SynMixCheckGoal(tp,g4,minc,i,c,g,smat,gc,mgchk,goalchk)
					Duel.Hint(HINT_SELECTMSG,tp,HINTMSG_SMATERIAL)
					local c4=cg:SelectUnselect(g+g4,tp,finish,cancel,minc,maxc)
					if not c4 then
						if finish then break
						else goto SynMixTargetSelectCancel end
					end
					if g:IsContains(c4) or g4:IsContains(c4) then goto SynMixTargetSelectStart end
					g4:AddCard(c4)
				end
				g:Merge(g4)
				if g:GetCount()>0 then
					g:KeepAlive()
					e:SetLabelObject(g)
					Auxiliary.SynchroRequireState[tp]=nil
					return true
				end
				::SynMixTargetSelectCancel::
				Auxiliary.SynchroRequireState[tp]=nil
				return false
			end
end
function Auxiliary.SynMixOperation(f1,f2,f3,f4,minct,maxct,gc)
	return	function(e,tp,eg,ep,ev,re,r,rp,c,smat,mg,min,max)
				local g=e:GetLabelObject()
				c:SetMaterial(g)
				Duel.SendtoGrave(g,REASON_MATERIAL+REASON_SYNCHRO)
				g:DeleteGroup()
			end
end
function Auxiliary.SynMixFilter1(c,f1,f2,f3,f4,minc,maxc,syncard,mg,smat,gc,mgchk,goalchk)
	return (not f1 or f1(c,syncard)) and mg:IsExists(Auxiliary.SynMixFilter2,1,c,f2,f3,f4,minc,maxc,syncard,mg,smat,c,gc,mgchk,goalchk)
end
function Auxiliary.SynMixFilter2(c,f2,f3,f4,minc,maxc,syncard,mg,smat,c1,gc,mgchk,goalchk)
	if f2 then
		return f2(c,syncard,c1)
			and (mg:IsExists(Auxiliary.SynMixFilter3,1,Group.FromCards(c1,c),f3,f4,minc,maxc,syncard,mg,smat,c1,c,gc,mgchk,goalchk)
				or minc==0 and Auxiliary.SynMixFilter4(c,nil,1,1,syncard,mg,smat,c1,nil,nil,gc,mgchk,goalchk))
	else
		return mg:IsExists(Auxiliary.SynMixFilter4,1,c1,f4,minc,maxc,syncard,mg,smat,c1,nil,nil,gc,mgchk,goalchk)
	end
end
function Auxiliary.SynMixFilter3(c,f3,f4,minc,maxc,syncard,mg,smat,c1,c2,gc,mgchk,goalchk)
	if f3 then
		return f3(c,syncard,c1,c2)
			and (mg:IsExists(Auxiliary.SynMixFilter4,1,Group.FromCards(c1,c2,c),f4,minc,maxc,syncard,mg,smat,c1,c2,c,gc,mgchk,goalchk)
				or minc==0 and Auxiliary.SynMixFilter4(c,nil,1,1,syncard,mg,smat,c1,c2,nil,gc,mgchk,goalchk))
	else
		return mg:IsExists(Auxiliary.SynMixFilter4,1,Group.FromCards(c1,c2),f4,minc,maxc,syncard,mg,smat,c1,c2,nil,gc,mgchk,goalchk)
	end
end
function Auxiliary.SynMixFilter4(c,f4,minc,maxc,syncard,mg1,smat,c1,c2,c3,gc,mgchk,goalchk)
	if f4 and not f4(c,syncard,c1,c2,c3) then return false end
	local sg=Group.FromCards(c1,c)
	if c2 then sg:AddCard(c2) end
	if c3 then sg:AddCard(c3) end
	local mg=mg1:Clone()
	if f4 then
		mg=mg:Filter(f4,sg,syncard,c1,c2,c3)
	else
		mg:Sub(sg)
	end
	return Auxiliary.SynMixCheck(mg,sg,minc-1,maxc-1,syncard,mg1,smat,gc,mgchk,goalchk)
end
function Auxiliary.SynMixCheck(mg,sg1,minc,maxc,syncard,mg1,smat,gc,mgchk,goalchk)
	local tp=syncard:GetControler()
	local sg=Group.CreateGroup()
	if minc<=0 and Auxiliary.SynMixCheckGoal(tp,sg1,0,0,syncard,sg,smat,gc,mgchk,goalchk) then return true end
	if maxc==0 then return false end
	local fulltraversal=#mg<=5 or mg1:IsExists(Card.IsHasEffect,1,nil,89818984)
	return mg:IsExists(Auxiliary.SynMixCheckRecursive,1,nil,tp,sg,mg,0,minc,maxc,syncard,sg1,smat,gc,mgchk,goalchk,fulltraversal)
end
function Auxiliary.SynMixCheckRecursive(c,tp,sg,mg,ct,minc,maxc,syncard,sg1,smat,gc,mgchk,goalchk,fulltraversal)
	sg:AddCard(c)
	ct=ct+1
	local res=Auxiliary.SynMixCheckGoal(tp,sg,minc,ct,syncard,sg1,smat,gc,mgchk,goalchk)
	if not res and ct<maxc
		and (fulltraversal or not Auxiliary.SynMixCheckPrune(sg,sg1,syncard)) then
		res=mg:IsExists(Auxiliary.SynMixCheckRecursive,1,sg,tp,sg,mg,ct,minc,maxc,syncard,sg1,smat,gc,mgchk,goalchk,fulltraversal)
	end
	sg:RemoveCard(c)
	ct=ct-1
	return res
end
function Auxiliary.SynMixCheckPrune(sg,sg1,syncard)
	local g=sg+sg1
	local sumlv=g:GetSum(Auxiliary.GetMinSynchroLevel,syncard)
	return sumlv>=syncard:GetLevel()
end
-- the material is in hand and don't has extra synchro material effect itself
-- that mean some other tuner added it as material
function Auxiliary.SynMixHandFilter(c,tp,syncard)
	if not c:IsLocation(LOCATION_HAND) then return false end
	local le={c:IsHasEffect(EFFECT_EXTRA_SYNCHRO_MATERIAL,tp)}
	for _,te in pairs(le) do
		local tf=te:GetValue()
		if Auxiliary.GetValueType(tf)=="function" then
			if tf(te,syncard) then return false end
		else
			if tf~=0 then return false end
		end
	end
	return true
end
function Auxiliary.SynMixHandCheck(g,tp,syncard)
	local hg=g:Filter(Auxiliary.SynMixHandFilter,nil,tp,syncard)
	local hct=hg:GetCount()
	if hct>0 then
		local found=false
		for c in Auxiliary.Next(g) do
			local he,hf,hmin,hmax=c:GetHandSynchro()
			if he then
				found=true
				if hf and hg:IsExists(Auxiliary.SynLimitFilter,1,c,hf,he,syncard) then return false end
				if (hmin and hct<hmin) or (hmax and hct>hmax) then return false end
			end
		end
		if not found then return false end
	end
	return true
end
function Auxiliary.SynMixCheckGoal(tp,sg,minc,ct,syncard,sg1,smat,gc,mgchk,goalchk)
	if goalchk then return true end
	if ct<minc then return false end
	local g=sg+sg1
	if Duel.GetLocationCountFromEx(tp,tp,g,syncard)<=0 then return false end
	if gc and not gc(g,syncard,tp) then return false end
	if smat and not g:IsContains(smat) then return false end
	if not Auxiliary.MustMaterialCheck(g,tp,EFFECT_MUST_BE_SMATERIAL) then return false end
	if not g:CheckWithSumEqual(Card.GetSynchroLevel,syncard:GetLevel(),g:GetCount(),g:GetCount(),syncard)
		and (not g:IsExists(Card.IsHasEffect,1,nil,89818984)
		or not g:CheckWithSumEqual(Auxiliary.GetSynchroLevelFlowerCardian,syncard:GetLevel(),g:GetCount(),g:GetCount(),syncard))
		then return false end
	if not (mgchk or Auxiliary.SynMixHandCheck(g,tp,syncard)) then return false end
	for c in Auxiliary.Next(g) do
		local le,lf,lloc,lmin,lmax=c:GetTunerLimit()
		if le then
			local lct=g:GetCount()-1
			if lloc then
				local llct=g:FilterCount(Card.IsLocation,c,lloc)
				if llct~=lct then return false end
			end
			if lf and g:IsExists(Auxiliary.SynLimitFilter,1,c,lf,le,syncard) then return false end
			if (lmin and lct<lmin) or (lmax and lct>lmax) then return false end
		end
	end
	return true
end
--Checking Tune Magician
function Auxiliary.TuneMagicianFilter(c,e)
	local f=e:GetValue()
	return f(e,c)
end
function Auxiliary.TuneMagicianCheckX(c,sg,ecode)
	local eset={c:IsHasEffect(ecode)}
	for _,te in pairs(eset) do
		if sg:IsExists(Auxiliary.TuneMagicianFilter,1,c,te) then return true end
	end
	return false
end
function Auxiliary.TuneMagicianCheckAdditionalXyz(g)
	return not g:IsExists(Auxiliary.TuneMagicianCheckX,1,nil,g,EFFECT_TUNE_MAGICIAN_X)
end
--deprecated, use plain function instead of this factory
function Auxiliary.TuneMagicianCheckAdditionalX(ecode)
	return	function(g)
				return not g:IsExists(Auxiliary.TuneMagicianCheckX,1,nil,g,ecode)
			end
end
function Auxiliary.SynGroupCheckLevelAddition(syncard)
	return	function(g)
				local sumlv=g:GetSum(Auxiliary.GetMinSynchroLevel,syncard)
				return sumlv<=syncard:GetLevel()
			end
end

--Xyz Summon
function Auxiliary.XyzAlterFilter(c,alterf,xyzc,e,tp,alterop)
	return alterf(c,e,tp,xyzc) and c:IsCanBeXyzMaterial(xyzc) and Duel.GetLocationCountFromEx(tp,tp,c,xyzc)>0
		and not c:IsHasEffect(EFFECT_XYZ_MIN_COUNT)
		and Auxiliary.MustMaterialCheck(c,tp,EFFECT_MUST_BE_XMATERIAL) and (not alterop or alterop(e,tp,0,c))
end
---Xyz monster, lv k*n
---@param c Card
---@param f function|nil
---@param lv integer
---@param ct integer
---@param alterf? function
---@param alterdesc? string
---@param maxct? integer
---@param alterop? function
function Auxiliary.AddXyzProcedure(c,f,lv,ct,alterf,alterdesc,maxct,alterop)
	if not maxct then maxct=ct end
	local e1=Effect.CreateEffect(c)
	e1:SetDescription(1165)
	e1:SetType(EFFECT_TYPE_FIELD)
	e1:SetCode(EFFECT_SPSUMMON_PROC)
	e1:SetProperty(EFFECT_FLAG_CANNOT_DISABLE+EFFECT_FLAG_UNCOPYABLE)
	e1:SetRange(LOCATION_EXTRA)
	e1:SetCondition(Auxiliary.XyzCondition(f,lv,ct,maxct,alterf,alterdesc,alterop))
	e1:SetTarget(Auxiliary.XyzTarget(f,lv,ct,maxct,alterf,alterdesc,alterop))
	e1:SetOperation(Auxiliary.XyzOperation(f,lv,ct,maxct,alterf,alterdesc,alterop))
	e1:SetValue(SUMMON_TYPE_XYZ)
	c:RegisterEffect(e1)
end
function Auxiliary.XyzCondition(f,lv,minct,maxct,alterf,alterdesc,alterop)
	return	function(e,c,og,min,max)
				if c==nil then return true end
				if c:IsType(TYPE_PENDULUM) and c:IsFaceup() then return false end
				local tp=c:GetControler()
				local mg=nil
				if og then
					mg=og
				else
					mg=Duel.GetFieldGroup(tp,LOCATION_MZONE,0)
				end
				if alterf and (not min or min<=1) then
					if mg:IsExists(Auxiliary.XyzAlterFilter,1,nil,alterf,c,e,tp,alterop) then
						return true
					end
				end
				local minc=minct
				local maxc=maxct
				if min then
					if min>minc then minc=min end
					if max<maxc then maxc=max end
				end
				if minct>=3 and mg:IsExists(Auxiliary.Xyz2XMaterialEffectFilter,1,nil,c,lv,f,tp) then
					return Auxiliary.CheckXyz2XMaterial(c,f,lv,minc,maxc,mg)
				else
					if minc>maxc then return false end
					return Duel.CheckXyzMaterial(c,f,lv,minc,maxc,og)
				end
			end
end
function Auxiliary.Xyz2XMaterialFilter(c,xyzc,lv,f)
	return c:IsFaceupEx() and c:IsCanBeXyzMaterial(xyzc) and c:IsXyzLevel(xyzc,lv) and (not f or f(c,xyzc))
end
function Auxiliary.Xyz2XMaterialEffectFilter(c,xyzc,lv,f,tp,checked)
	if not checked and not Auxiliary.Xyz2XMaterialFilter(c,xyzc,lv,f) then return false end
	local e=c:IsHasEffect(EFFECT_DOUBLE_XMATERIAL,tp)
	if not e then return false end
	local tg=e:GetTarget()
	if tg and not tg(e,xyzc,tp) then return false end
	return true
end
function Auxiliary.Xyz2XMaterialGoal(g,tp,xyzc,minc)
	if Duel.GetLocationCountFromEx(tp,tp,g,xyzc)<=0 then return false end
	local lg=g:Filter(Card.IsHasEffect,nil,EFFECT_XYZ_MIN_COUNT,tp)
	for c in Auxiliary.Next(lg) do
		local le=c:IsHasEffect(EFFECT_XYZ_MIN_COUNT)
		local ct=le:GetValue()
		if #g<ct then return false end
	end
	local ct2=0
	local limit_table={}
	for c in Auxiliary.Next(g) do
		local le=c:IsHasEffect(EFFECT_DOUBLE_XMATERIAL,tp)
		if le then
			local tg=le:GetTarget()
			local limit_value=le:GetValue() -- not fully implemented: assuming Hard once per turn effects
			if (not tg or tg(le,xyzc,tp)) and (not limit_value or not limit_table[limit_value]) then
				ct2=ct2+1
				if limit_value then
					limit_table[limit_value]=true
				end
			end
		end
	end
	return #g+ct2>=minc
end
function Auxiliary.CheckXyz2XMaterial(c,f,lv,minc,maxc,mg)
	local tp=c:GetControler()
	mg=mg:Filter(Auxiliary.Xyz2XMaterialFilter,nil,c,lv,f)
	local sg=Duel.GetMustMaterial(tp,EFFECT_MUST_BE_XMATERIAL)
	if sg:IsExists(Auxiliary.MustMaterialCounterFilter,1,nil,mg) then return false end
	Duel.SetSelectedCard(sg)
	Auxiliary.GCheckAdditional=Auxiliary.TuneMagicianCheckAdditionalXyz
	local res=mg:CheckSubGroup(Auxiliary.Xyz2XMaterialGoal,2,maxc,tp,c,minc)
	Auxiliary.GCheckAdditional=nil
	return res
end
function Auxiliary.XyzTarget(f,lv,minct,maxct,alterf,alterdesc,alterop)
	return	function(e,tp,eg,ep,ev,re,r,rp,chk,c,og,min,max)
				if og and not min then
					return true
				end
				local minc=minct
				local maxc=maxct
				if min then
					if min>minc then minc=min end
					if max<maxc then maxc=max end
				end
				local b1=true
				local b2=false
				local altg=nil
				local mg=nil
				if og then
					mg=og
				else
					mg=Duel.GetFieldGroup(tp,LOCATION_MZONE,0)
				end
				if alterf and (not min or min<=1) then
					altg=mg:Filter(Auxiliary.XyzAlterFilter,nil,alterf,c,e,tp,alterop)
					if minct>=3 and mg:IsExists(Auxiliary.Xyz2XMaterialEffectFilter,1,nil,c,lv,f,tp) then
						b1=Auxiliary.CheckXyz2XMaterial(c,f,lv,minc,maxc,mg)
					else
						b1=Duel.CheckXyzMaterial(c,f,lv,minc,maxc,og)
					end
					b2=#altg>0
				end
				local g=nil
				if b2 and (not b1 or Duel.SelectYesNo(tp,alterdesc)) then
					e:SetLabel(1)
					local cancel=Duel.IsSummonCancelable()
					Duel.Hint(HINT_SELECTMSG,tp,HINTMSG_XMATERIAL)
					local tc=altg:SelectUnselect(nil,tp,false,cancel,1,1)
					if tc then
						g=Group.FromCards(tc)
						if alterop then alterop(e,tp,1,tc) end
					end
				else
					e:SetLabel(0)
					if minct>=3 and mg:IsExists(Auxiliary.Xyz2XMaterialEffectFilter,1,nil,c,lv,f,tp) then
						mg=mg:Filter(Auxiliary.Xyz2XMaterialFilter,nil,c,lv,f)
						local cancel=Duel.IsSummonCancelable()
						local sg=Duel.GetMustMaterial(tp,EFFECT_MUST_BE_XMATERIAL)
						Duel.SetSelectedCard(sg)
						Duel.Hint(HINT_SELECTMSG,tp,HINTMSG_XMATERIAL)
						Auxiliary.GCheckAdditional=Auxiliary.TuneMagicianCheckAdditionalXyz
						g=mg:SelectSubGroup(tp,Auxiliary.Xyz2XMaterialGoal,cancel,2,maxc,tp,c,minc)
						Auxiliary.GCheckAdditional=nil
					else
						g=Duel.SelectXyzMaterial(tp,c,f,lv,minc,maxc,og)
					end
				end
				if g then
					g:KeepAlive()
					e:SetLabelObject(g)
					return true
				else return false end
			end
end
function Auxiliary.XyzOperation(f,lv,minct,maxct,alterf,alterdesc,alterop)
	return	function(e,tp,eg,ep,ev,re,r,rp,c,og,min,max)
				if og and not min then
					Auxiliary.Xyz2XMaterialOperation(tp,og,c,minct,maxct)
					local sg=Group.CreateGroup()
					local tc=og:GetFirst()
					while tc do
						local sg1=tc:GetOverlayGroup()
						sg:Merge(sg1)
						tc=og:GetNext()
					end
					Duel.SendtoGrave(sg,REASON_RULE)
					c:SetMaterial(og)
					Duel.Overlay(c,og)
				else
					local mg=e:GetLabelObject()
					if e:GetLabel()==1 then
						local mg2=mg:GetFirst():GetOverlayGroup()
						if mg2:GetCount()~=0 then
							Duel.Overlay(c,mg2)
						end
					else
						Auxiliary.Xyz2XMaterialOperation(tp,mg,c,minct,maxct)
						local sg=Group.CreateGroup()
						local tc=mg:GetFirst()
						while tc do
							local sg1=tc:GetOverlayGroup()
							sg:Merge(sg1)
							tc=mg:GetNext()
						end
						Duel.SendtoGrave(sg,REASON_RULE)
					end
					c:SetMaterial(mg)
					Duel.Overlay(c,mg)
					mg:DeleteGroup()
				end
			end
end
function Auxiliary.Xyz2XMaterialOperation(tp,mg,xyzc,minct,maxct)
	local sg=mg:Clone()
	while #sg<minct do
		local g=sg:Filter(Auxiliary.Xyz2XMaterialEffectFilter,nil,xyzc,nil,nil,tp,true)
		if #g>1 then
			Duel.Hint(HINT_SELECTMSG,tp,HINTMSG_RESOLVECARD)
			g=g:Select(tp,1,1,nil)
		end
		local tc=g:GetFirst()
		local te=tc:IsHasEffect(EFFECT_DOUBLE_XMATERIAL,tp)
		Duel.Hint(HINT_CARD,0,tc:GetCode())
		te:UseCountLimit(tp)
		sg:RemoveCard(tc)
		minct=minct-2
	end
end
local function constraint_key(key,options,c,g)
	if options.check then key=refine(key,options.check_classifier,c,g) end
	if options.goal and (not options.check or options.goal_classifier~=options.check_classifier) then
		key=refine(key,options.goal_classifier,c,g)
	end
	return key
end

-- Wrap the material-specific goal without sharing hooks across summons.
-- Off-field classes are usable only if no card can inspect its partners.
local function material_group(mg,fg,gf,link,lmat,goal)
	if link and type(gf)~="table" then return goal end
	local opt=type(gf)=="table" and gf or {goal=gf}
	local check=opt.check
	if not link then
		check=function(sg,c)
			return Auxiliary.TuneMagicianCheckAdditionalXyz(sg) and (not opt.check or opt.check(sg,c))
		end
	end
	local settings={check=check,goal=goal}
	local unsafe=link and mg:IsExists(Card.IsHasEffect,1,nil,EFFECT_EXTRA_LINK_MATERIAL)
		or not link and mg:IsExists(Card.IsHasEffect,1,nil,EFFECT_TUNE_MAGICIAN_X)
	if unsafe or opt.check and not opt.check_classifier or opt.goal and not opt.goal_classifier
		or not mg:IsExists(Auxiliary.OffFieldClassifier,1,nil) then return settings end
	local root={}
	local function classify(c,g)
		if c:IsLocation(LOCATION_ONFIELD) or c==lmat or fg:IsContains(c) then return nil end
		if not link and c:IsHasEffect(EFFECT_XYZ_MIN_COUNT) then return nil end
		local key=root
		if link then
			local count=Auxiliary.GetLinkCount(c)
			root[count]=root[count] or {}
			key=root[count]
		end
		return constraint_key(key,opt,c,g)
	end
	settings.check_classifier=classify
	settings.goal_classifier=classify
	return settings
end

---Xyz monster, any condition(level free)
---@param c Card
---@param f function|nil
---@param gf function|table|nil Optional goal or {check,check_classifier,goal,goal_classifier}
---@param minc integer
---@param maxc integer
---@param alterf? function
---@param alterdesc? string
---@param alterop? function
function Auxiliary.AddXyzProcedureLevelFree(c,f,gf,minc,maxc,alterf,alterdesc,alterop)
	local e1=Effect.CreateEffect(c)
	e1:SetDescription(1165)
	e1:SetType(EFFECT_TYPE_FIELD)
	e1:SetCode(EFFECT_SPSUMMON_PROC)
	e1:SetProperty(EFFECT_FLAG_CANNOT_DISABLE+EFFECT_FLAG_UNCOPYABLE)
	e1:SetRange(LOCATION_EXTRA)
	e1:SetCondition(Auxiliary.XyzLevelFreeCondition(f,gf,minc,maxc,alterf,alterdesc,alterop))
	e1:SetTarget(Auxiliary.XyzLevelFreeTarget(f,gf,minc,maxc,alterf,alterdesc,alterop))
	e1:SetOperation(Auxiliary.XyzLevelFreeOperation(f,gf,minc,maxc,alterf,alterdesc,alterop))
	e1:SetValue(SUMMON_TYPE_XYZ)
	c:RegisterEffect(e1)
end
-- not fully implemented: EFFECT_DOUBLE_XMATERIAL is not supported
function Auxiliary.XyzLevelFreeFilter(c,xyzc,f)
	return (not c:IsOnField() or c:IsFaceup()) and c:IsCanBeXyzMaterial(xyzc) and (not f or f(c,xyzc))
end
function Auxiliary.XyzLevelFreeGoal(g,tp,xyzc,gf)
	if Duel.GetLocationCountFromEx(tp,tp,g,xyzc)<=0 then return false end
	if type(gf)=="table" then gf=gf.goal end
	if gf and not gf(g,xyzc,tp) then return false end
	local lg=g:Filter(Card.IsHasEffect,nil,EFFECT_XYZ_MIN_COUNT)
	for c in Auxiliary.Next(lg) do
		local le=c:IsHasEffect(EFFECT_XYZ_MIN_COUNT)
		local ct=le:GetValue()
		if #g<ct then return false end
	end
	return true
end
function Auxiliary.XyzLevelFreeCondition(f,gf,minct,maxct,alterf,alterdesc,alterop)
	return	function(e,c,og,min,max)
				if c==nil then return true end
				if c:IsType(TYPE_PENDULUM) and c:IsFaceup() then return false end
				local tp=c:GetControler()
				local minc=minct
				local maxc=maxct
				if min then
					if min>minc then minc=min end
					if max<maxc then maxc=max end
				end
				if maxc<minc then return false end
				local mg=nil
				if og then
					mg=og
				else
					mg=Duel.GetFieldGroup(tp,LOCATION_MZONE,0)
				end
				if alterf and (not min or min<=1) then
					if mg:IsExists(Auxiliary.XyzAlterFilter,1,nil,alterf,c,e,tp,alterop) then
						return true
					end
				end
				mg=mg:Filter(Auxiliary.XyzLevelFreeFilter,nil,c,f)
				local sg=Duel.GetMustMaterial(tp,EFFECT_MUST_BE_XMATERIAL)
				if sg:IsExists(Auxiliary.MustMaterialCounterFilter,1,nil,mg) then return false end
				Duel.SetSelectedCard(sg)
				return mg:CheckSubGroup(material_group(mg,sg,gf,false,nil,Auxiliary.XyzLevelFreeGoal),minc,maxc,tp,c,gf)
			end
end
function Auxiliary.XyzLevelFreeTarget(f,gf,minct,maxct,alterf,alterdesc,alterop)
	return	function(e,tp,eg,ep,ev,re,r,rp,chk,c,og,min,max)
				if og and not min then
					return true
				end
				local minc=minct
				local maxc=maxct
				if min then
					if min>minc then minc=min end
					if max<maxc then maxc=max end
				end
				local mg=nil
				if og then
					mg=og
				else
					mg=Duel.GetFieldGroup(tp,LOCATION_MZONE,0)
				end
				local b1=true
				local b2=false
				local altg=nil
				local sg=Duel.GetMustMaterial(tp,EFFECT_MUST_BE_XMATERIAL)
				if alterf and (not min or min<=1) then
					altg=mg:Filter(Auxiliary.XyzAlterFilter,nil,alterf,c,e,tp,alterop)
					mg=mg:Filter(Auxiliary.XyzLevelFreeFilter,nil,c,f)
					Duel.SetSelectedCard(sg)
					b1=mg:CheckSubGroup(material_group(mg,sg,gf,false,nil,Auxiliary.XyzLevelFreeGoal),minc,maxc,tp,c,gf)
					b2=#altg>0
				else
					mg=mg:Filter(Auxiliary.XyzLevelFreeFilter,nil,c,f)
				end
				local g=nil
				local cancel=Duel.IsSummonCancelable()
				if b2 and (not b1 or Duel.SelectYesNo(tp,alterdesc)) then
					e:SetLabel(1)
					Duel.Hint(HINT_SELECTMSG,tp,HINTMSG_XMATERIAL)
					local tc=altg:SelectUnselect(nil,tp,false,cancel,1,1)
					if tc then
						g=Group.FromCards(tc)
						if alterop then alterop(e,tp,1,tc) end
					end
				else
					e:SetLabel(0)
					Duel.Hint(HINT_SELECTMSG,tp,HINTMSG_XMATERIAL)
					Duel.SetSelectedCard(sg)
					g=mg:SelectSubGroup(tp,material_group(mg,sg,gf,false,nil,Auxiliary.XyzLevelFreeGoal),cancel,minc,maxc,tp,c,gf)
				end
				if g and g:GetCount()>0 then
					g:KeepAlive()
					e:SetLabelObject(g)
					return true
				else return false end
			end
end
function Auxiliary.XyzLevelFreeOperation(f,gf,minct,maxct,alterf,alterdesc,alterop)
	return	function(e,tp,eg,ep,ev,re,r,rp,c,og,min,max)
				if og and not min then
					local sg=Group.CreateGroup()
					local tc=og:GetFirst()
					while tc do
						local sg1=tc:GetOverlayGroup()
						sg:Merge(sg1)
						tc=og:GetNext()
					end
					Duel.SendtoGrave(sg,REASON_RULE)
					c:SetMaterial(og)
					Duel.Overlay(c,og)
				else
					local mg=e:GetLabelObject()
					if e:GetLabel()==1 then
						local mg2=mg:GetFirst():GetOverlayGroup()
						if mg2:GetCount()~=0 then
							Duel.Overlay(c,mg2)
						end
					else
						local sg=Group.CreateGroup()
						local tc=mg:GetFirst()
						while tc do
							local sg1=tc:GetOverlayGroup()
							sg:Merge(sg1)
							tc=mg:GetNext()
						end
						Duel.SendtoGrave(sg,REASON_RULE)
					end
					c:SetMaterial(mg)
					Duel.Overlay(c,mg)
					mg:DeleteGroup()
				end
			end
end

--Fusion Summon

-- Fusion names may have multiple values. Attributes and races are masks.
-- Monster-specific overrides replace both members of the pair.
function Auxiliary.FusionCheckPair(fc,name,check,classifier)
	local override=fc[name.."_check"]
	if not override then return check,classifier end
	local key=fc[name.."_classifier"]
	if not key then return override,nil end
	return override,function(c,g) return key(c,g,fc) end
end
function Auxiliary.FusionCodeKey(c)
	return table.concat({c:GetFusionCode()},",")
end
function Auxiliary.FusionAttributeKey(c)
	return c:GetFusionAttribute()
end
function Auxiliary.DifferentFusionCodes(g,c)
	return not g:IsExists(Card.IsFusionCode,1,c,c:GetFusionCode())
end
function Auxiliary.DifferentFusionAttributes(g,c)
	return not g:IsExists(Card.IsFusionAttribute,1,c,c:GetFusionAttribute())
end
function Auxiliary.DifferentFusionRaces(g,c)
	return not g:IsExists(Card.IsRace,1,c,c:GetRace())
end

local function any_material(filters)
	return function(...)
		for _,f in ipairs(filters) do
			if f(...) then return true end
		end
		return false
	end
end

-- Keep named alternatives static, even when sharing a slot with a function.
-- The second return value is a factory only for legacy function predicates.
local function material_filter(match,mode,codes)
	if type(match)=="number" then
		codes[match]=true
		return function(c,fc,sub)
			return c:IsFusionCode(match) or sub and c:CheckFusionSubstitute(fc)
		end
	elseif type(match)=="function" then
		local filter
		if mode=="mix" and not Auxiliary.SimpleCardFilters[match] then
			filter=function(c,fc,sub,mg,sg)
				return match(c,fc,sub,mg,sg) and not c:IsHasEffect(6205579)
			end
		else
			filter=function(c,fc,sub)
				return match(c,fc,sub) and not c:IsHasEffect(6205579)
			end
		end
		if not mode or Auxiliary.SimpleCardFilters[match] then return filter end
		return filter,function(resolve) return resolve(filter) end
	end
	assert(type(match)=="table" and #match>0,"Expected a Fusion Material")
	local filters,builders={},{}
	for i,v in ipairs(match) do
		assert(type(v)=="number" or mode and type(v)=="function","Expected a material code")
		filters[i],builders[i]=material_filter(v,mode,codes)
	end
	if not next(builders) then return any_material(filters) end
	return any_material(filters),function(resolve)
		local current={}
		for i,f in ipairs(filters) do
			current[i]=builders[i] and builders[i](resolve) or f
		end
		return any_material(current)
	end
end

-- Probe only old Mix callbacks. A single access to either group invalidates
-- classification for the entire pool, including other cards the filter sees.
local function build_parts(proc,mg,fc,sub,chkfnf,gc,tp,e)
	local touched,probe1,probe2
	local function trap()
		touched=true
		error("Fusion Material group accessed",0)
	end
	local function resolve(f)
		if proc.mode=="rep" then return f end
		if not probe1 then
			local mt={__index=trap,__len=trap,__add=trap,__sub=trap,__newindex=trap}
			probe1,probe2=setmetatable({},mt),setmetatable({},mt)
		end
		return function(c,fc,sub)
			if touched then return false end
			local ok,res=pcall(f,c,fc,sub,probe1,probe2)
			if not ok then touched=true end
			return ok and res
		end
	end
	local current={}
	for k,v in pairs(proc) do current[k]=v end
	current.parts={}
	for i,part in ipairs(proc.parts) do
		if not part.build then
			current.parts[i]=part
		else
			local built={}
			for k,v in pairs(part) do built[k]=v end
			if proc.mode then
				built.resolved=part.build(resolve)
			else
				local spec=part.build(mg,fc,sub,chkfnf,gc,tp,e)
				if type(spec)~="table" or spec[1]~=nil then spec={match=spec} end
				assert(spec.min==nil and spec.max==nil,"Material counts must be fixed at registration")
				for _,key in ipairs({"match","check","check_classifier","goal","goal_classifier"}) do
					if spec[key]~=nil then built[key]=spec[key] end
				end
				built.filter=material_filter(built.match,nil,{})
			end
			current.parts[i]=built
		end
	end
	current.invalid=function() return touched end
	return current
end

local function fusion_pool(proc,g,fc,sub,notfusion)
	local summon=notfusion and SUMMON_TYPE_SPECIAL or SUMMON_TYPE_FUSION
	local matrix={}
	if proc.mode=="rep" and #proc.parts==1 and not sub then
		local part=proc.parts[1]
		local pool=g:Filter(Auxiliary.FConditionFilterMix,fc,fc,false,notfusion,part.resolved or part.filter)
		local row={1}
		for c in Auxiliary.Next(pool) do matrix[c]=row end
		return pool,matrix
	end
	local mg=Group.CreateGroup()
	for c in Auxiliary.Next(g:Clone()) do
		if c~=fc and c:IsCanBeFusionMaterial(fc,summon) then
			local row,valid={},false
			for i,part in ipairs(proc.parts) do
				if part.same then
					row[i]=row[part.same]
				else
					local f=part.resolved or part.filter
					local plain=f(c,fc,false)
					-- Allowing substitutes cannot invalidate a normal match.
					local repl=not plain and sub and f(c,fc,true)
					if part.build and proc.mode=="mix" then
						if proc.invalid() then return end
						-- Preserve the old nil-group eligibility test.
						local eligible=part.filter(c,fc,sub and not plain)
						if (not eligible)~=(not (plain or repl)) then return end
					end
					row[i]=plain and 1 or repl and 2 or 0
				end
				if row[i]>0 then valid=true end
			end
			if valid then
				matrix[c]=row
				mg:AddCard(c)
			end
		end
	end
	return mg,matrix
end

local function fusion_classes(proc,mg,matrix,must,gc,zone,tune)
	local root={}
	local function classify(c,g)
		if proc.mode=="mix" and Auxiliary.HasGCheckAdditional() then return nil end
		if tune or c==gc or must:IsContains(c) or zone and c:IsLocation(LOCATION_ONFIELD) then return nil end
		local key=constraint_key(root,proc.options,c,g)
		if Auxiliary.FCheckAdditional then key=refine(key,Auxiliary.FCheckClassifier,c,g) end
		if Auxiliary.FGoalCheckAdditional then key=refine(key,Auxiliary.FGoalCheckClassifier,c,g) end
		for i,part in ipairs(proc.parts) do
			if not key then return nil end
			local state=matrix[c][i]
			key[state]=key[state] or {}
			key=key[state]
			if state>0 then key=constraint_key(key,part,c,g) end
		end
		return key
	end
	return Auxiliary.GroupClasses(mg,classify)
end

-- Solve a partial selection by assigning each physical card to exactly one
-- part. A subsequent click may admit a different assignment of the same cards.
local function fusion_search(proc,mg,matrix,tp,fc,gc,sub,flags)
	local options,parts=proc.options,proc.parts
	local zone=flags&0xff~=PLAYER_NONE
	local tune=flags&0x300==0 and mg:IsExists(Card.IsHasEffect,1,nil,EFFECT_TUNE_MAGICIAN_F)
	local must=Duel.GetMustMaterial(tp,EFFECT_MUST_BE_FMATERIAL)
	if #(must-mg)>0 then return end
	local classes=fusion_classes(proc,mg,matrix,must,gc,zone,tune)
	-- The legacy repeat contract checks the whole player-selected prefix,
	-- then each extension. Some old effects rely on fixed slots going first.
	local ordered=proc.mode=="rep" and Auxiliary.FCheckAdditional
	local legacy=proc.mode=="mix" and Auxiliary.HasGCheckAdditional() and Auxiliary.GCheckAdditional
	local locked
	local blocked=zone and not ordered and not legacy and Duel.GetLocationCountFromEx(tp,tp,nil,fc)<=0
	local owner,available,used,groups,assigned={},{},{},{},{}
	for i,class in ipairs(classes) do
		available[i]=#class
		for _,c in ipairs(class) do owner[c]=i end
	end
	for j,part in ipairs(parts) do
		used[j]=0
		if part.check or part.goal then groups[j]=Group.CreateGroup() end
		-- Distinct names or attributes bound the number of usable cards even
		-- when the same name occurs in multiple classes (e.g. substitutes).
		local distinct=part.check==Auxiliary.DifferentFusionCodes and Card.GetFusionCode
			or part.check==Auxiliary.dabcheck and Card.GetAttribute
		local seen=distinct and {}
		local count=0
		for i,class in ipairs(classes) do
			assigned[(j-1)*#classes+i]=0
			if matrix[class[1]][j]>0 then
				if distinct then
					for _,c in ipairs(class) do
						local key=distinct(c)
						if not seen[key] then seen[key]=true count=count+1 end
					end
				else
					count=count+#class
				end
			end
		end
		if count<part.min then return end
	end
	local all=Group.CreateGroup()
	local required,exact,memo
	local limit=math.min(8192,262144//#assigned)
	local extend=proc.mode=="rep" and not Auxiliary.FCheckAdditional and not Auxiliary.FGoalCheckAdditional and not tune
	local spare,distinct,others
	if not options.check and not options.goal and not legacy and not tune
		and not Auxiliary.FCheckAdditional and not Auxiliary.FGoalCheckAdditional then
		for j,part in ipairs(parts) do
			if part.check==Auxiliary.DifferentFusionCodes and not part.goal then distinct=j break end
		end
	end
	local function finish()
		for j,part in ipairs(parts) do
			if part.goal and not part.goal(groups[j],fc) then return false end
		end
		if options.goal and not options.goal(all,fc) then return false end
		if ordered and #must>0 and #(must-all)>0 then return false end
		if tune and all:IsExists(Auxiliary.TuneMagicianCheckX,1,nil,all,EFFECT_TUNE_MAGICIAN_F) then return false end
		if zone and Duel.GetLocationCountFromEx(tp,tp,all,fc)<=0 then return false end
		if Auxiliary.FCheckAdditional and not Auxiliary.FCheckAdditional(tp,all,fc) then return false end
		if Auxiliary.FGoalCheckAdditional and not Auxiliary.FGoalCheckAdditional(tp,all,fc) then return false end
		-- One witness can certify several next clicks. Remove one unlocked,
		-- optional off-field material from a distinct-name part. An off-field
		-- replacement with a fresh name leaves all other requirements intact.
		if distinct and not exact and not others then
			local group=groups[distinct]
			local free=(group-locked-must):SearchCard(Auxiliary.OffFieldClassifier)
			if free then others=group-free end
		end
		return true
	end
	local search
	local function put(c,i,j,replacement,first)
		local part=parts[j]
		local kind=matrix[c][j]
		if kind==0 or kind==2 and not replacement or used[j]>=part.max then return false end
		local k=(j-1)*#classes+i
		used[j]=used[j]+1
		assigned[k]=assigned[k]+1
		local group=groups[j]
		if group then group:AddCard(c) end
		all:AddCard(c)
		local ok=(not part.check or part.check(group,c,fc))
			and (not options.check or options.check(all,c,fc))
			and (not legacy or locked:IsContains(c) or legacy(all,c,mg))
			and (not ordered or #all<#required or ordered(tp,all,fc))
			and search(replacement and kind==1,first)
		all:RemoveCard(c)
		if group then group:RemoveCard(c) end
		assigned[k]=assigned[k]-1
		used[j]=used[j]-1
		return ok
	end
	local function expand(replacement,first)
		local needed,best,choices=0,nil,math.huge
		for j,part in ipairs(parts) do
			local shortage=part.min-used[j]
			if shortage>0 then
				needed=needed+shortage
				-- For one part the whole remaining pool is already eligible.
				-- put() still enforces the one-use substitute rule.
				local n=#mg-#all
				if #parts>1 then
					n=0
					for i,class in ipairs(classes) do
						local kind=matrix[class[1]][j]
						if kind==1 or kind==2 and replacement then n=n+available[i] end
					end
				end
				if n<shortage then return false end
				if ordered then
					if not best or best==1 then best=j end
				elseif n<choices then
					best,choices=j,n
				end
			end
		end
		if not best and #all>=proc.min and finish() then
			if exact and extend and used[1]<parts[1].max then spare=replacement and 2 or 1 end
			return true
		end
		if exact or #all>=proc.max or #all+needed>#mg then return false end
		-- If no zone is open, an off-field extension alone cannot help.
		-- Try a field card in any role first, then restart optional enumeration
		-- so that earlier classes remain eligible. Always recheck at finish.
		local free_zone=(blocked or ordered and zone) and Duel.GetLocationCountFromEx(tp,tp,all,fc)<=0
		if free_zone then best=nil first=1 end
		for i=first,#classes do
			local c0=classes[i][1]
			if available[i]>0 and (not free_zone or not ordered and c0:IsLocation(LOCATION_ONFIELD)
				or ordered and c0:IsControler(tp) and c0:IsLocation(LOCATION_MZONE)) then
				local c
				for _,tc in ipairs(classes[i]) do
					if not all:IsContains(tc) then c=tc break end
				end
				available[i]=available[i]-1
				local ok=false
				if best then
					ok=put(c,i,best,replacement,1)
				else
					for j=1,#parts do
						if put(c,i,j,replacement,(free_zone or ordered) and 1 or i) then ok=true break end
					end
				end
				available[i]=available[i]+1
				if ok then return true end
			end
		end
		return false
	end
	local function step(replacement,first)
		if #all<#required then
			local c=required[#all+1]
			local i=owner[c]
			if not i then return false end
			available[i]=available[i]-1
			for j=1,#parts do
				if put(c,i,j,replacement,1) then
					available[i]=available[i]+1
					return true
				end
			end
			available[i]=available[i]+1
			return false
		end
		return expand(replacement,first)
	end
	search=function(replacement,first)
		if not memo then return step(replacement,first) end
		local key=first..(replacement and "+" or "-")..table.concat(assigned,",")
		if memo[key]~=nil then return memo[key] end
		local ok=step(replacement,first)
		if memo.size<limit then memo[key]=ok memo.size=memo.size+1 end
		return ok
	end
	local function solve(sg,c,final)
		locked=sg
		-- A complete assignment with a spare repeat slot proves this extension.
		-- On a miss, search again: earlier cards may need to change roles.
		if final then spare,others=nil,nil end
		if others and c and matrix[c][distinct]==1 and Auxiliary.OffFieldClassifier(c)
			and Auxiliary.DifferentFusionCodes(others,c) then return true end
		if spare and c and matrix[c][1]>0 and matrix[c][1]<=spare then
			if not zone or not c:IsLocation(LOCATION_ONFIELD) or Duel.GetLocationCountFromEx(tp,tp,sg+c,fc)>0 then return true end
		end
		if final and (#sg<proc.min or #(must-sg)>0) then return false end
		exact=final
		required={}
		for tc in Auxiliary.Next(sg) do required[#required+1]=tc end
		if c then required[#required+1]=c end
		if not ordered then
			for tc in Auxiliary.Next(must) do
				if tc~=c and not sg:IsContains(tc) then required[#required+1]=tc end
			end
		end
		if #required>proc.max then return false end
		memo=#classes<#mg and (proc.min>=3 or #parts==1 and parts[1].check and proc.max>2) and {size=0} or nil
		return search(sub,1)
	end
	return solve,classes
end

-- Legacy Mix predicates see the assigned prefix including the candidate,
-- except on the last slot. Step a counter rather than expanding repeats.
local function ordered_match(c,mg,sg,fc,sub,parts,index,left)
	local f=parts[index].filter
	if left==1 and index==#parts then return f(c,fc,sub,mg,sg) end
	sg:AddCard(c)
	local plain=f(c,fc,false,mg,sg)
	local ok=false
	if plain or sub and f(c,fc,true,mg,sg) then
		if left==1 then
			index=index+1
			left=parts[index].min
		else
			left=left-1
		end
		ok=mg:IsExists(ordered_match,1,sg,mg,sg,fc,sub and plain,parts,index,left)
	end
	sg:RemoveCard(c)
	return ok
end
local function ordered_goal(parts,sg,fc,sub)
	return sg:IsExists(ordered_match,1,nil,sg,Group.CreateGroup(),fc,sub,parts,1,parts[1].min)
end

-- A group-sensitive legacy filter may observe materials in other slots.
-- Keep one unclassified part and validate the original slot order on the
-- entire assignment. The original nil-group prefilter still defines the pool.
local function ordered_mix(proc,g,fc,sub,notfusion)
	local filters=proc.filters
	local function goal(sg)
		return ordered_goal(proc.parts,sg,fc,sub)
	end
	local part={min=proc.min,max=proc.max}
	local pool=g:Filter(Auxiliary.FConditionFilterMix,fc,fc,sub,notfusion,table.unpack(filters))
	local matrix={}
	for c in Auxiliary.Next(pool) do matrix[c]={1} end
	return {mode="mix",options={goal=goal},min=part.min,max=part.max,parts={part}},pool,matrix
end

local function fusion_run(proc,e,g,gc,flags,tp)
	local fc=e:GetHandler()
	local selecting=tp~=nil
	tp=tp or fc:GetControler()
	if not g then return not not proc.options.insf and Auxiliary.MustMaterialCheck(nil,tp,EFFECT_MUST_BE_FMATERIAL) end
	local notfusion=flags&0x200~=0
	local sub=(proc.options.sub or flags&0x100~=0) and not notfusion
	local rep=proc.mode=="rep"
	local ordered=proc.mode=="mix" and Auxiliary.HasGCheckAdditional()
	-- A fixed slot absent from the pool is a proof of failure. Conversely
	-- a legal minimum-size group proves success without building the matrix.
	if not selecting and rep and #proc.parts>=2 and #proc.parts<=4 and not gc
		and not Auxiliary.FCheckAdditional and not Auxiliary.FGoalCheckAdditional then
		local repeated,fixed=proc.parts[1],proc.parts[2].filter
		local pool=g:Filter(Auxiliary.FConditionFilterMix,fc,fc,sub,notfusion,table.unpack(proc.filters))
		local c=pool:SearchCard(fixed,fc,sub)
		if not c or #pool<proc.min then return false end
		local trial=Group.FromCards(c)
		for tc in Auxiliary.Next(pool) do
			trial:AddCard(tc)
			if #trial==proc.min then break end
		end
		if Auxiliary.FCheckMixRepGoal(tp,trial,fc,sub,flags,repeated.filter,repeated.min,repeated.max,table.unpack(proc.filters,2)) then return true end
	end
	-- A cheap positive witness avoids building the entire matrix in the
	-- common case. Only the original fixed-slot goal can certify this group.
	if not selecting and proc.mode=="mix" and proc.min<=5 and not ordered and not gc then
		local trial=Group.CreateGroup()
		for c in Auxiliary.Next(g:Clone()) do
			if c~=fc and Auxiliary.FConditionFilterMix(c,fc,sub,notfusion,table.unpack(proc.filters)) then
				trial:AddCard(c)
				if #trial==proc.min then
					if ordered_goal(proc.parts,trial,fc,sub)
						and (flags&0xff==PLAYER_NONE or Duel.GetLocationCountFromEx(tp,tp,trial,fc)>0)
						and (not Auxiliary.FCheckAdditional or Auxiliary.FCheckAdditional(tp,trial,fc))
						and Auxiliary.FCheckMixRepGoalCheck(tp,trial,fc,flags) then return true end
					break
				end
			end
		end
		if #trial<proc.min then return false end
	end
	local mg,matrix
	if not ordered then
		if proc.dynamic then proc=build_parts(proc,g,fc,sub,flags,gc,tp,e) end
		mg,matrix=fusion_pool(proc,g,fc,sub,notfusion)
	end
	if not mg then
		proc,mg,matrix=ordered_mix(proc,g,fc,sub,notfusion)
	end
	if not selecting and not proc.mode and #proc.parts==1 and not gc and #mg==proc.min
		and not Auxiliary.FCheckAdditional then
		local part=proc.parts[1]
		local sg=Group.CreateGroup()
		for c in Auxiliary.Next(mg) do
			if matrix[c][1]==2 then
				if not sub then return false end
				sub=false
			end
			sg:AddCard(c)
			if part.check and not part.check(sg,c,fc) or proc.options.check and not proc.options.check(sg,c,fc) then return false end
		end
		return (not part.goal or part.goal(sg,fc)) and (not proc.options.goal or proc.options.goal(sg,fc))
			and (flags&0xff==PLAYER_NONE or Duel.GetLocationCountFromEx(tp,tp,sg,fc)>0)
			and Auxiliary.FCheckMixRepGoalCheck(tp,sg,fc,flags)
	end
	local solve,classes
	if #mg>=proc.min and (not gc or mg:IsContains(gc)) then
		solve,classes=fusion_search(proc,mg,matrix,tp,fc,gc,sub,flags)
	end
	local sg=Group.CreateGroup()
	if gc then sg:AddCard(gc) end
	if not selecting then
		if not solve then return false end
		if rep and not gc and Auxiliary.FCheckAdditional then
			for _,class in ipairs(classes) do
				if solve(sg,class[1],false) then return true end
			end
			return false
		end
		return solve(sg,nil,false)
	end
	local cancel=notfusion and Duel.GetCurrentChain()==0
	if not solve then Duel.SetFusionMaterial(Group.CreateGroup()) return end
	if not rep then
		Duel.Hint(HINT_SELECTMSG,tp,HINTMSG_FMATERIAL)
		if gc then sg:SelectUnselect(Group.CreateGroup(),tp,false,false,proc.min,proc.max) end
	end
	local finish=false
	while #sg<proc.max do
		finish=solve(sg,nil,true)
		local cg=Group.CreateGroup()
		for _,class in ipairs(classes) do
			for _,c in ipairs(class) do
				if not sg:IsContains(c) then
					if solve(sg,c,false) then
						for _,tc in ipairs(class) do
							if not sg:IsContains(tc) then cg:AddCard(tc) end
						end
					end
					break
				end
			end
		end
		if #cg==0 then break end
		if rep then Duel.Hint(HINT_SELECTMSG,tp,HINTMSG_FMATERIAL) end
		local undo=rep and gc and sg-gc or sg
		local tc=cg:SelectUnselect(undo,tp,finish,cancel and (rep or not finish),proc.min,proc.max)
		if not tc then break end
		if tc==gc then
			if cancel then sg:Clear() break end
		elseif sg:IsContains(tc) then
			sg:RemoveCard(tc)
		else
			sg:AddCard(tc)
		end
	end
	if #sg<proc.max and not finish then sg:Clear() end
	Duel.SetFusionMaterial(sg)
end

local function compile_fusion(options,parts,mode)
	assert(type(options)=="table","Expected Fusion options")
	local codes,filters,seen={},{},{}
	local proc={options=options,parts=parts,filters=filters,mode=mode,min=0,max=0}
	for i,part in ipairs(parts) do
		local lo,hi=part.min,part.max
		if lo==nil then lo=1 end
		if hi==nil then hi=lo end
		assert(math.type(lo)=="integer" and math.type(hi)=="integer" and lo>=0 and hi>=lo,"Invalid Fusion Material count")
		part.min,part.max=lo,hi
		-- Repeated slots share a match result but keep independent quotas,
		-- partial checks and goals.
		if part.build then
			assert(type(part.build)=="function","Expected a Fusion Material builder")
			if part.match then part.filter=material_filter(part.match,nil,codes) end
		else
			part.same=seen[part.match]
			if part.same then
				part.filter=filters[part.same]
			else
				part.filter,part.build=material_filter(part.match,mode,codes)
				seen[part.match]=i
			end
		end
		if part.build then proc.dynamic=true end
		filters[i]=part.filter
		proc.min,proc.max=proc.min+lo,proc.max+hi
	end
	-- A total range can restrict combinations of optional material parts.
	local lo,hi=options.min,options.max
	assert((lo==nil or math.type(lo)=="integer" and lo>=0)
		and (hi==nil or math.type(hi)=="integer" and hi>=0),"Invalid total Fusion Material count")
	if lo then proc.min=math.max(proc.min,lo) end
	if hi then proc.max=math.min(proc.max,hi) end
	assert(proc.min>0 and proc.min<=proc.max,"Invalid total Fusion Material count")
	return proc,codes
end

local function fusion_parts(...)
	local parts={}
	for i=1,select("#",...) do
		local spec=select(i,...)
		if type(spec)=="table" then
			local part={}
			for k,v in pairs(spec) do part[k]=v end
			parts[i]=part
		else
			parts[i]={match=spec}
		end
	end
	return parts
end

-- Material names and counts are properties of the card, not of a particular
-- duel. Never call build at registration or store its results on the card.
local function register_fusion(fc,options,parts,mode)
	if fc:IsStatus(STATUS_COPYING_EFFECT) then return end
	local mt=getmetatable(fc)
	local proc,codes=compile_fusion(options,parts,mode)
	-- Old Mix and MixRep provide their names and count bounds statically.
	local metadata=options.metadata or {}
	if metadata.material then
		codes={}
		for k,v in pairs(metadata.material) do
			local code=v==true and k or v
			assert(math.type(code)=="integer" and code>0,"Expected a Fusion Material code")
			codes[code]=true
		end
		mt.material=codes
	elseif mt.material==nil then
		mt.material=codes
	end
	if metadata.material_count then
		mt.material_count=metadata.material_count
	elseif mt.material_count==nil then
		mt.material_count={proc.min,proc.max}
	end
	for code in pairs(codes) do Auxiliary.AddCodeList(fc,code) end
	local e1=Effect.CreateEffect(fc)
	e1:SetType(EFFECT_TYPE_SINGLE)
	e1:SetProperty(EFFECT_FLAG_CANNOT_DISABLE+EFFECT_FLAG_UNCOPYABLE)
	e1:SetCode(EFFECT_FUSION_MATERIAL)
	e1:SetCondition(function(e,g,gc,flags) return fusion_run(proc,e,g,gc,flags) end)
	e1:SetOperation(function(e,tp,eg,ep,ev,re,r,rp,gc,flags) fusion_run(proc,e,eg,gc,flags,tp) end)
	fc:RegisterEffect(e1)
end

---Register a Fusion Monster. Each part is a code, a function(c,fc,sub), or
---{match=code|codes|filter,min=1,max=min}. Both options and parts accept
---check(g,c,fc) after adding c to g and goal(g,fc) for the final assignment, with
---optional check_classifier(c,g) and goal_classifier(c,g) respectively.
---options.min and options.max can narrow the total count across all parts.
---A part only sees materials assigned to it. Each card fills one part.
---A normal match must remain valid when substitutes are allowed. Filters
---must not introduce a group dependency only in that skipped branch.
---A part may define build(mg,fc,sub,chkfnf,gc,tp,e) returning a matcher
---or overrides for match and the four constraint fields. Counts stay fixed.
---Optional options.metadata.material and material_count override inferred values.
function Auxiliary.AddFusionProc(fc,options,...)
	register_fusion(fc,options,fusion_parts(...))
end

---Fusion monster, mixed materials (fixed count)
---@param fcard Card
---@param sub boolean Can be fusion summoned with substitute material
---@param insf boolean Can be fusion summoned with no material (Instant Fusion)
---@param ... number|function|table
function Auxiliary.AddFusionProcMix(fcard,sub,insf,...)
	local parts={}
	for _,match in ipairs({...}) do
		local last=parts[#parts]
		if last and last.match==match then
			last.min=last.min+1
		else
			parts[#parts+1]={match=match,min=1}
		end
	end
	register_fusion(fcard,{sub=sub,insf=insf},parts,"mix")
end
-- Compatibility factories receive filters that have already been wrapped.
local function prepared_fusion(insf,sub,mode,filters,lo,hi)
	local parts,distinct,dynamic={},{},false
	for i,f in ipairs(filters) do
		local last=parts[#parts]
		if mode=="mix" and last and last.filter==f then
			last.min,last.max=last.min+1,last.max+1
		else
			local part={filter=f,min=i==1 and lo or 1,max=i==1 and hi or 1}
			if mode=="mix" and not Auxiliary.SimpleCardFilters[f] then part.build=function(resolve) return resolve(f) end end
			if part.build then dynamic=true end
			parts[#parts+1]=part
			distinct[#distinct+1]=f
		end
	end
	return {mode=mode,options={insf=insf,sub=sub},parts=parts,filters=distinct,
		dynamic=dynamic,min=#filters-1+lo,max=#filters-1+hi}
end
function Auxiliary.FConditionMix(insf,sub,...)
	local proc=prepared_fusion(insf,sub,"mix",{...},1,1)
	return function(e,g,gc,flags) return fusion_run(proc,e,g,gc,flags) end
end
function Auxiliary.FOperationMix(insf,sub,...)
	local proc=prepared_fusion(insf,sub,"mix",{...},1,1)
	return function(e,tp,eg,ep,ev,re,r,rp,gc,flags) fusion_run(proc,e,eg,gc,flags,tp) end
end
function Auxiliary.FConditionFilterMix(c,fc,sub,notfusion,...)
	local check_type=notfusion and SUMMON_TYPE_SPECIAL or SUMMON_TYPE_FUSION
	if not c:IsCanBeFusionMaterial(fc,check_type) then return false end
	for i,f in ipairs({...}) do
		if f(c,fc,sub) then return true end
	end
	return false
end
function Auxiliary.FCheckMix(c,mg,sg,fc,sub,fun1,fun2,...)
	if fun2 then
		sg:AddCard(c)
		local res=false
		if fun1(c,fc,false,mg,sg) then
			res=mg:IsExists(Auxiliary.FCheckMix,1,sg,mg,sg,fc,sub,fun2,...)
		elseif sub and fun1(c,fc,true,mg,sg) then
			res=mg:IsExists(Auxiliary.FCheckMix,1,sg,mg,sg,fc,false,fun2,...)
		end
		sg:RemoveCard(c)
		return res
	else
		return fun1(c,fc,sub,mg,sg)
	end
end
--if sg1 is subset of sg2 then not Auxiliary.FCheckAdditional(tp,sg1,fc) -> not Auxiliary.FCheckAdditional(tp,sg2,fc)
function Auxiliary.FCheckMixGoal(sg,tp,fc,sub,chkfnf,...)
	local chkf=chkfnf&0xff
	local not_fusion=chkfnf&(0x100|0x200)>0
	if not not_fusion and sg:IsExists(Auxiliary.TuneMagicianCheckX,1,nil,sg,EFFECT_TUNE_MAGICIAN_F) then return false end
	if not Auxiliary.MustMaterialCheck(sg,tp,EFFECT_MUST_BE_FMATERIAL) then return false end
	local g=Group.CreateGroup()
	return sg:IsExists(Auxiliary.FCheckMix,1,nil,sg,g,fc,sub,...) and (chkf==PLAYER_NONE or Duel.GetLocationCountFromEx(tp,tp,sg,fc)>0)
		and (not Auxiliary.FCheckAdditional or Auxiliary.FCheckAdditional(tp,sg,fc))
		and (not Auxiliary.FGoalCheckAdditional or Auxiliary.FGoalCheckAdditional(tp,sg,fc))
end

---Fusion monster, mixed material * minc to maxc + material + ...
---@param fcard Card
---@param sub boolean Can be fusion summoned with substitute material
---@param insf boolean Can be fusion summoned with no material (Instant Fusion)
---@param fun1 number|function|table
---@param minc integer
---@param maxc integer
---@param ... number|function|table
function Auxiliary.AddFusionProcMixRep(fcard,sub,insf,fun1,minc,maxc,...)
	local parts={{match=fun1,min=minc,max=maxc}}
	for i,match in ipairs({...}) do parts[i+1]={match=match} end
	register_fusion(fcard,{sub=sub,insf=insf},parts,"rep")
end
function Auxiliary.FConditionMixRep(insf,sub,fun1,minc,maxc,...)
	local proc=prepared_fusion(insf,sub,"rep",{fun1,...},minc,maxc)
	return function(e,g,gc,flags) return fusion_run(proc,e,g,gc,flags) end
end
function Auxiliary.FOperationMixRep(insf,sub,fun1,minc,maxc,...)
	local proc=prepared_fusion(insf,sub,"rep",{fun1,...},minc,maxc)
	return function(e,tp,eg,ep,ev,re,r,rp,gc,flags) fusion_run(proc,e,eg,gc,flags,tp) end
end
function Auxiliary.FCheckMixRep(sg,g,fc,sub,chkf,fun1,minc,maxc,fun2,...)
	if fun2 then
		return sg:IsExists(Auxiliary.FCheckMixRepFilter,1,g,sg,g,fc,sub,chkf,fun1,minc,maxc,fun2,...)
	else
		local ct1=sg:FilterCount(fun1,g,fc,sub)
		local ct2=sg:FilterCount(fun1,g,fc,false)
		return ct1==sg:GetCount()-g:GetCount() and ct1-ct2<=1
	end
end
function Auxiliary.FCheckMixRepFilter(c,sg,g,fc,sub,chkf,fun1,minc,maxc,fun2,...)
	if fun2(c,fc,sub) then
		g:AddCard(c)
		sub=sub and fun2(c,fc,false)
		local res=Auxiliary.FCheckMixRep(sg,g,fc,sub,chkf,fun1,minc,maxc,...)
		g:RemoveCard(c)
		return res
	end
	return false
end
function Auxiliary.FCheckMixRepGoalCheck(tp,sg,fc,chkfnf)
	local not_fusion=chkfnf&(0x100|0x200)>0
	if not not_fusion and sg:IsExists(Auxiliary.TuneMagicianCheckX,1,nil,sg,EFFECT_TUNE_MAGICIAN_F) then return false end
	if not Auxiliary.MustMaterialCheck(sg,tp,EFFECT_MUST_BE_FMATERIAL) then return false end
	if Auxiliary.FGoalCheckAdditional and not Auxiliary.FGoalCheckAdditional(tp,sg,fc) then return false end
	return true
end
function Auxiliary.FCheckMixRepGoal(tp,sg,fc,sub,chkfnf,fun1,minc,maxc,...)
	local chkf=chkfnf&0xff
	if sg:GetCount()<minc+#{...} or sg:GetCount()>maxc+#{...} then return false end
	if not (chkf==PLAYER_NONE or Duel.GetLocationCountFromEx(tp,tp,sg,fc)>0) then return false end
	if Auxiliary.FCheckAdditional and not Auxiliary.FCheckAdditional(tp,sg,fc) then return false end
	if not Auxiliary.FCheckMixRepGoalCheck(tp,sg,fc,chkfnf) then return false end
	local g=Group.CreateGroup()
	return Auxiliary.FCheckMixRep(sg,g,fc,sub,chkf,fun1,minc,maxc,...)
end
function Auxiliary.FCheckMixRepTemplate(c,cond,tp,mg,sg,g,fc,sub,chkfnf,fun1,minc,maxc,...)
	for i,f in ipairs({...}) do
		if f(c,fc,sub) then
			g:AddCard(c)
			local subf=sub and f(c,fc,false)
			local t={...}
			table.remove(t,i)
			local res=cond(tp,mg,sg,g,fc,subf,chkfnf,fun1,minc,maxc,table.unpack(t))
			g:RemoveCard(c)
			if res then return true end
		end
	end
	if maxc>0 then
		if fun1(c,fc,sub) then
			g:AddCard(c)
			local subf1=sub and fun1(c,fc,false)
			local res=cond(tp,mg,sg,g,fc,subf1,chkfnf,fun1,minc-1,maxc-1,...)
			g:RemoveCard(c)
			if res then return true end
		end
	end
	return false
end
function Auxiliary.FCheckMixRepSelectedCond(tp,mg,sg,g,...)
	if g:GetCount()<sg:GetCount() then
		return sg:IsExists(Auxiliary.FCheckMixRepSelected,1,g,tp,mg,sg,g,...)
	else
		return Auxiliary.FCheckSelectMixRep(tp,mg,sg,g,...)
	end
end
function Auxiliary.FCheckMixRepSelected(c,...)
	return Auxiliary.FCheckMixRepTemplate(c,Auxiliary.FCheckMixRepSelectedCond,...)
end
function Auxiliary.FCheckSelectMixRep(tp,mg,sg,g,fc,sub,flags,fun1,minc,maxc,...)
	-- g has already been assigned by the caller. Keep those cards in one
	-- fixed part and solve only the remaining capacities.
	local proc=prepared_fusion(false,sub,"rep",{fun1,...},math.max(minc,0),maxc)
	if #g>0 then
		local function fixed(c) return g:IsContains(c) end
		proc.parts[#proc.parts+1]={filter=fixed,min=#g,max=#g}
		proc.min,proc.max=proc.min+#g,proc.max+#g
	end
	local pool,matrix=fusion_pool(proc,mg,fc,sub,flags&0x200~=0)
	if #pool==0 then return false end
	local solve=fusion_search(proc,pool,matrix,tp,fc,nil,sub,flags)
	return solve~=nil and solve(g,nil,false)
end
function Auxiliary.FCheckSelectMixRepAll(c,tp,mg,sg,g,fc,sub,chkf,fun1,minc,maxc,fun2,...)
	if fun2 then
		if fun2(c,fc,sub) then
			g:AddCard(c)
			local subf2=sub and fun2(c,fc,false)
			local res=Auxiliary.FCheckSelectMixRep(tp,mg,sg,g,fc,subf2,chkf,fun1,minc,maxc,...)
			g:RemoveCard(c)
			return res
		end
	elseif maxc>0 and fun1(c,fc,sub) then
		g:AddCard(c)
		local subf1=sub and fun1(c,fc,false)
		local res=Auxiliary.FCheckSelectMixRep(tp,mg,sg,g,fc,subf1,chkf,fun1,minc-1,maxc-1)
		g:RemoveCard(c)
		return res
	end
	return false
end
function Auxiliary.FCheckSelectMixRepM(c,tp,...)
	return c:IsControler(tp) and c:IsLocation(LOCATION_MZONE)
		and Auxiliary.FCheckMixRepTemplate(c,Auxiliary.FCheckSelectMixRep,tp,...)
end
function Auxiliary.FSelectMixRep(c,tp,mg,sg,fc,sub,flags,fun1,minc,maxc,...)
	local proc=prepared_fusion(false,sub,"rep",{fun1,...},minc,maxc)
	local pool,matrix=fusion_pool(proc,mg,fc,sub,flags&0x200~=0)
	if not pool:IsContains(c) then return false end
	local solve=fusion_search(proc,pool,matrix,tp,fc,nil,sub,flags)
	return solve~=nil and solve(sg,c,false)
end

---Fusion monster, name + name
---@param c Card
---@param code1 integer
---@param code2 integer
---@param sub boolean
---@param insf boolean
function Auxiliary.AddFusionProcCode2(c,code1,code2,sub,insf)
	Auxiliary.AddFusionProcMix(c,sub,insf,code1,code2)
end
---Fusion monster, name + name + name
---@param c Card
---@param code1 integer
---@param code2 integer
---@param code3 integer
---@param sub boolean
---@param insf boolean
function Auxiliary.AddFusionProcCode3(c,code1,code2,code3,sub,insf)
	Auxiliary.AddFusionProcMix(c,sub,insf,code1,code2,code3)
end
---Fusion monster, name + name + name + name
---@param c Card
---@param code1 integer
---@param code2 integer
---@param code3 integer
---@param code4 integer
---@param sub boolean
---@param insf boolean
function Auxiliary.AddFusionProcCode4(c,code1,code2,code3,code4,sub,insf)
	Auxiliary.AddFusionProcMix(c,sub,insf,code1,code2,code3,code4)
end
---Fusion monster, name * n
---@param c Card
---@param code1 integer
---@param cc integer
---@param sub boolean
---@param insf boolean
function Auxiliary.AddFusionProcCodeRep(c,code1,cc,sub,insf)
	register_fusion(c,{sub=sub,insf=insf},{{match=code1,min=cc}},"mix")
end
---Fusion monster, name * minc to maxc
---@param c Card
---@param code1 integer|table
---@param minc integer
---@param maxc integer
---@param sub boolean
---@param insf boolean
function Auxiliary.AddFusionProcCodeRep2(c,code1,minc,maxc,sub,insf)
	Auxiliary.AddFusionProcMixRep(c,sub,insf,code1,minc,maxc)
end
---Fusion monster, name + condition * n
---@param c Card
---@param code1 integer|table
---@param f function|table
---@param cc integer
---@param sub boolean
---@param insf boolean
function Auxiliary.AddFusionProcCodeFun(c,code1,f,cc,sub,insf)
	register_fusion(c,{sub=sub,insf=insf},{{match=code1},{match=f,min=cc}},"mix")
end
---Fusion monster, condition + condition
---@param c Card
---@param f1 function|table
---@param f2 function|table
---@param insf boolean
function Auxiliary.AddFusionProcFun2(c,f1,f2,insf)
	Auxiliary.AddFusionProcMix(c,false,insf,f1,f2)
end
---Fusion monster, condition * n
---@param c Card
---@param f function|table
---@param cc integer
---@param insf boolean
function Auxiliary.AddFusionProcFunRep(c,f,cc,insf)
	register_fusion(c,{sub=false,insf=insf},{{match=f,min=cc}},"mix")
end
---Fusion monster, condition * minc to maxc
---@param c Card
---@param f function|table
---@param minc integer
---@param maxc integer
---@param insf boolean
function Auxiliary.AddFusionProcFunRep2(c,f,minc,maxc,insf)
	Auxiliary.AddFusionProcMixRep(c,false,insf,f,minc,maxc)
end
---Fusion monster, condition1 + condition2 * n
---@param c Card
---@param f1 function|table
---@param f2 function|table
---@param cc integer
---@param insf boolean
function Auxiliary.AddFusionProcFunFun(c,f1,f2,cc,insf)
	register_fusion(c,{sub=false,insf=insf},{{match=f1},{match=f2,min=cc}},"mix")
end
--Fusion monster, condition1 + condition2 * minc to maxc
function Auxiliary.AddFusionProcFunFunRep(c,f1,f2,minc,maxc,insf)
	Auxiliary.AddFusionProcMixRep(c,false,insf,f2,minc,maxc,f1)
end
---Fusion monster, name + condition * minc to maxc
---@param c Card
---@param code1 integer|table
---@param f function|table
---@param minc integer
---@param maxc integer
---@param sub boolean
---@param insf boolean
function Auxiliary.AddFusionProcCodeFunRep(c,code1,f,minc,maxc,sub,insf)
	Auxiliary.AddFusionProcMixRep(c,sub,insf,f,minc,maxc,code1)
end
---Fusion monster, name + name + condition * minc to maxc
---@param c Card
---@param code1 integer|table
---@param code2 integer|table
---@param f function|table
---@param minc integer
---@param maxc integer
---@param sub boolean
---@param insf boolean
function Auxiliary.AddFusionProcCode2FunRep(c,code1,code2,f,minc,maxc,sub,insf)
	Auxiliary.AddFusionProcMixRep(c,sub,insf,f,minc,maxc,code1,code2)
end
---Fusion monster, Shaddoll materials
---@param c Card
---@param attr integer
function Auxiliary.AddFusionProcShaddoll(c,attr)
	local e1=Effect.CreateEffect(c)
	e1:SetType(EFFECT_TYPE_SINGLE)
	e1:SetProperty(EFFECT_FLAG_CANNOT_DISABLE+EFFECT_FLAG_UNCOPYABLE)
	e1:SetCode(EFFECT_FUSION_MATERIAL)
	e1:SetCondition(Auxiliary.FShaddollCondition(attr))
	e1:SetOperation(Auxiliary.FShaddollOperation(attr))
	c:RegisterEffect(e1)
end
function Auxiliary.FShaddollFilter(c,fc,attr)
	return (Auxiliary.FShaddollFilter1(c) or Auxiliary.FShaddollFilter2(c,attr)) and c:IsCanBeFusionMaterial(fc) and not c:IsHasEffect(6205579)
end
function Auxiliary.FShaddollExFilter(c,fc,attr,fe)
	return c:IsFaceup() and not c:IsImmuneToEffect(fe) and Auxiliary.FShaddollFilter(c,fc,attr)
end
function Auxiliary.FShaddollFilter1(c)
	return c:IsFusionSetCard(0x9d)
end
function Auxiliary.FShaddollFilter2(c,attr)
	return c:IsFusionAttribute(attr) or c:IsHasEffect(4904633)
end
function Auxiliary.FShaddollSpFilter1(c,fc,tp,mg,exg,attr,chkf)
	return mg:IsExists(Auxiliary.FShaddollSpFilter2,1,c,fc,tp,c,attr,chkf)
		or (exg and exg:IsExists(Auxiliary.FShaddollSpFilter2,1,c,fc,tp,c,attr,chkf))
end
function Auxiliary.FShaddollSpFilter2(c,fc,tp,mc,attr,chkf)
	local sg=Group.FromCards(c,mc)
	if sg:IsExists(Auxiliary.TuneMagicianCheckX,1,nil,sg,EFFECT_TUNE_MAGICIAN_F) then return false end
	if not Auxiliary.MustMaterialCheck(sg,tp,EFFECT_MUST_BE_FMATERIAL) then return false end
	if Auxiliary.FCheckAdditional and not Auxiliary.FCheckAdditional(tp,sg,fc)
		or Auxiliary.FGoalCheckAdditional and not Auxiliary.FGoalCheckAdditional(tp,sg,fc) then return false end
	return ((Auxiliary.FShaddollFilter1(c) and Auxiliary.FShaddollFilter2(mc,attr))
		or (Auxiliary.FShaddollFilter2(c,attr) and Auxiliary.FShaddollFilter1(mc)))
		and (chkf==PLAYER_NONE or Duel.GetLocationCountFromEx(tp,tp,sg,fc)>0)
end
function Auxiliary.FShaddollCondition(attr)
	return 	function(e,g,gc,chkf)
				if g==nil then return Auxiliary.MustMaterialCheck(nil,e:GetHandlerPlayer(),EFFECT_MUST_BE_FMATERIAL) end
				local c=e:GetHandler()
				local mg=g:Filter(Auxiliary.FShaddollFilter,nil,c,attr)
				local tp=e:GetHandlerPlayer()
				local fc=Duel.GetFieldCard(tp,LOCATION_FZONE,0)
				local exg=nil
				if fc and fc:IsHasEffect(81788994) and fc:IsCanRemoveCounter(tp,0x16,3,REASON_EFFECT) then
					local fe=fc:IsHasEffect(81788994)
					exg=Duel.GetMatchingGroup(Auxiliary.FShaddollExFilter,tp,0,LOCATION_MZONE,mg,c,attr,fe)
				end
				if gc then
					if not mg:IsContains(gc) then return false end
					return Auxiliary.FShaddollSpFilter1(gc,c,tp,mg,exg,attr,chkf)
				end
				return mg:IsExists(Auxiliary.FShaddollSpFilter1,1,nil,c,tp,mg,exg,attr,chkf)
			end
end
function Auxiliary.FShaddollOperation(attr)
	return	function(e,tp,eg,ep,ev,re,r,rp,gc,chkf)
				local c=e:GetHandler()
				local mg=eg:Filter(Auxiliary.FShaddollFilter,nil,c,attr)
				local fc=Duel.GetFieldCard(tp,LOCATION_FZONE,0)
				local exg=nil
				if fc and fc:IsHasEffect(81788994) and fc:IsCanRemoveCounter(tp,0x16,3,REASON_EFFECT) then
					local fe=fc:IsHasEffect(81788994)
					exg=Duel.GetMatchingGroup(Auxiliary.FShaddollExFilter,tp,0,LOCATION_MZONE,mg,c,attr,fe)
				end
				local g=nil
				if gc then
					g=Group.FromCards(gc)
					mg:RemoveCard(gc)
				else
					Duel.Hint(HINT_SELECTMSG,tp,HINTMSG_FMATERIAL)
					g=mg:FilterSelect(tp,Auxiliary.FShaddollSpFilter1,1,1,nil,c,tp,mg,exg,attr,chkf)
					mg:Sub(g)
				end
				if exg and exg:IsExists(Auxiliary.FShaddollSpFilter2,1,nil,c,tp,g:GetFirst(),attr,chkf)
					and (mg:GetCount()==0 or (exg:GetCount()>0 and Duel.SelectYesNo(tp,Auxiliary.Stringid(81788994,0)))) then
					fc:RemoveCounter(tp,0x16,3,REASON_EFFECT)
					Duel.Hint(HINT_SELECTMSG,tp,HINTMSG_FMATERIAL)
					local sg=exg:FilterSelect(tp,Auxiliary.FShaddollSpFilter2,1,1,nil,c,tp,g:GetFirst(),attr,chkf)
					g:Merge(sg)
				else
					Duel.Hint(HINT_SELECTMSG,tp,HINTMSG_FMATERIAL)
					local sg=mg:FilterSelect(tp,Auxiliary.FShaddollSpFilter2,1,1,nil,c,tp,g:GetFirst(),attr,chkf)
					g:Merge(sg)
				end
				Duel.SetFusionMaterial(g)
			end
end

--Fusion Summon Effect
function Auxiliary.FMaterialFilter(c,e,tp)
	return c:IsCanBeFusionMaterial()
end
function Auxiliary.FMaterialRemoveFilter(c,e,tp)
	return c:IsAbleToRemove()
end
function Auxiliary.FMaterialToGraveFilter(c,e,tp)
	return c:IsAbleToGrave()
end
function Auxiliary.FMaterialToGrave(mat)
	Duel.SendtoGrave(mat,REASON_EFFECT+REASON_MATERIAL+REASON_FUSION)
end
function Auxiliary.FMaterialRemove(mat)
	Duel.Remove(mat,POS_FACEUP,REASON_EFFECT+REASON_MATERIAL+REASON_FUSION)
end
function Auxiliary.FMaterialToDeck(mat)
	Duel.SendtoDeck(mat,nil,2,REASON_EFFECT+REASON_MATERIAL+REASON_FUSION)
end
---Add Fusion Summon with table `params`.
---@param c Card
---@param params table
---@return Effect
function Auxiliary.AddFusionEffectProcUltimate(c,params)
	--filter,mat_location,mat_filter,mat_operation,gc,reg,get_extra_mat,include_this_card
	--grave_filter,grave_operation,removed_filter,removed_operation,deck_filter,deck_operation,extra_filter,extra_operation
	--get_fcheck,get_gcheck,get_fgoalcheck,foperation,fcheck,gcheck,fgoalcheck,spsummon_nocheck
	--category,opinfo,mat_operation2,foperation2
	if params.mat_location==nil then params.mat_location=LOCATION_HAND+LOCATION_MZONE end
	if params.mat_filter==nil then params.mat_filter=Auxiliary.FMaterialFilter end
	if params.mat_operation==nil then params.mat_operation=Auxiliary.FMaterialToGrave end
	if params.grave_filter==nil then params.grave_filter=Auxiliary.FMaterialRemoveFilter end
	if params.grave_operation==nil then params.grave_operation=Auxiliary.FMaterialRemove end
	if params.removed_operation==nil then params.removed_operation=params.mat_operation end
	if params.deck_filter==nil then params.deck_filter=Auxiliary.FMaterialToGraveFilter end
	if params.deck_operation==nil then params.deck_operation=params.mat_operation end
	if params.extra_filter==nil then params.extra_filter=Auxiliary.FMaterialToGraveFilter end
	if params.extra_operation==nil then params.extra_operation=params.mat_operation end
	if params.spsummon_nocheck==nil then params.spsummon_nocheck=false end
	if params.category==nil then params.category=0 end
	local e1=Effect.CreateEffect(c)
	e1:SetCategory(CATEGORY_SPECIAL_SUMMON|CATEGORY_FUSION_SUMMON|params.category)
	e1:SetTarget(Auxiliary.FusionEffectUltimateTarget(params))
	e1:SetOperation(Auxiliary.FusionEffectUltimateOperation(params))
	if params.reg~=false then
		e1:SetType(EFFECT_TYPE_ACTIVATE)
		e1:SetCode(EVENT_FREE_CHAIN)
		c:RegisterEffect(e1)
	end
	return e1
end
Auxiliary.FMaterialBase=nil
-- Resolve dynamic keys in the same scope as the check they describe.
local function fusion_effect_checks(params,e,tp,fc,checking)
	local t={fcheck=params.fcheck,fclassifier=params.fclassifier,
		fgoalcheck=params.fgoalcheck,fgoalclassifier=params.fgoalclassifier,
		gcheck=params.gcheck}
	local target=fc
	if checking then target=nil end
	if params.get_gcheck then
		t.gcheck=params.get_gcheck(e,tp,target)
	end
	if params.get_fcheck then
		t.fcheck=params.get_fcheck(fc,e,tp)
		t.fclassifier=nil
	end
	if params.get_fclassifier then t.fclassifier=params.get_fclassifier(fc,e,tp) end
	if params.get_fgoalcheck then
		t.fgoalcheck=params.get_fgoalcheck(fc,e,tp)
		t.fgoalclassifier=nil
	end
	if params.get_fgoalclassifier then t.fgoalclassifier=params.get_fgoalclassifier(fc,e,tp) end
	return t
end
function Auxiliary.FusionEffectUltimateFilter(c,e,tp,mg,chkf,params)
	--mg,gc,f1,f2,get_fcheck,spsummon_nocheck
	if not c:IsType(TYPE_FUSION) then return false end
	if not c:IsCanBeSpecialSummoned(e,SUMMON_TYPE_FUSION,tp,params.spsummon_nocheck,false) then return false end
	if params.filter1 and not params.filter1(c) then return false end
	if params.filter2 and not params.filter2(c) then return false end
	local config=params.checks or params
	if params.chain then
		-- Chain Material historically checks the dynamic Fusion condition
		-- and the goal, without the ordinary material-pool restrictions.
		local chain=params.chain
		config={get_fcheck=chain.get_fcheck,get_fclassifier=chain.get_fclassifier,
			fgoalcheck=chain.fgoalcheck,fgoalclassifier=chain.fgoalclassifier,
			get_fgoalcheck=chain.get_fgoalcheck,get_fgoalclassifier=chain.get_fgoalclassifier}
	end
	local t=fusion_effect_checks(config,e,tp,c,true)
	return Auxiliary.WithFusionChecks(t,Card.CheckFusionMaterial,c,mg,params.gc,chkf)
end
function Auxiliary.FusionEffectUltimateMatFilter(c,e,tp,f)
	return not c:IsImmuneToEffect(e) and (not f or f(c,e,tp))
end
function Auxiliary.FusionEffectUltimateMatLocFilter(c,e,tp,loc,f)
	return not c:IsLocation(loc) or (not f or f(c,e,tp))
end
function Auxiliary.FusionEffectUltimateTarget(params)
	return	function(e,tp,eg,ep,ev,re,r,rp,chk)
				if chk==0 then
					local chkf=tp
					local gc
					if params.include_this_card then
						gc=e:GetHandler()
					end
					local mgall,mgbase=Duel.GetFusionMaterial(tp,params.mat_location)
					local mgex=Group.CreateGroup()
					if params.get_extra_mat then mgex=params.get_extra_mat(e,tp,eg,ep,ev,re,r,rp) end
					mgall:Merge(mgex)
					mgbase:Merge(mgex)
					local mg1=mgall:Filter(Auxiliary.FusionEffectUltimateMatFilter,nil,e,tp,params.mat_filter)
						:Filter(Auxiliary.FusionEffectUltimateMatLocFilter,nil,e,tp,LOCATION_GRAVE,params.grave_filter)
						:Filter(Auxiliary.FusionEffectUltimateMatLocFilter,nil,e,tp,LOCATION_REMOVED,params.removed_filter)
						:Filter(Auxiliary.FusionEffectUltimateMatLocFilter,nil,e,tp,LOCATION_DECK,params.deck_filter)
						:Filter(Auxiliary.FusionEffectUltimateMatLocFilter,nil,e,tp,LOCATION_EXTRA,params.extra_filter)
					if gc then mg1:AddCard(gc) end
					Auxiliary.FMaterialBase=mgbase:Filter(Auxiliary.IsInGroup,nil,mg1)
					local res=Duel.IsExistingMatchingCard(Auxiliary.FusionEffectUltimateFilter,tp,LOCATION_EXTRA,0,1,nil,e,tp,mg1,chkf,{
						filter1=params.filter,
						gc=gc,
						checks=params,
						spsummon_nocheck=params.spsummon_nocheck
					})
					if not res then
						local ce=Duel.GetChainMaterial(tp)
						if ce~=nil then
							local fgroup=ce:GetTarget()
							local mg2=fgroup(ce,e,tp):Filter(Auxiliary.FusionEffectUltimateMatFilter,nil,e,tp,params.mat_filter)
							local mf=ce:GetValue()
							res=Duel.IsExistingMatchingCard(Auxiliary.FusionEffectUltimateFilter,tp,LOCATION_EXTRA,0,1,nil,e,tp,mg2,chkf,{
								filter1=params.filter,
								filter2=mf,
								gc=gc,
								chain=params
							})
						end
					end
					Auxiliary.FMaterialBase=nil
					return res
				end
				Duel.SetOperationInfo(0,CATEGORY_SPECIAL_SUMMON,nil,1,tp,LOCATION_EXTRA)
				if params.mat_operation==Auxiliary.FMaterialRemove
					or params.grave_operation==Auxiliary.FMaterialRemove
					or params.deck_operation==Auxiliary.FMaterialRemove then
					Duel.SetOperationInfo(0,CATEGORY_REMOVE,nil,1,tp,params.mat_location)
					e:SetCategory(e:GetCategory()|CATEGORY_REMOVE)
				end
				if params.mat_operation==Auxiliary.FMaterialToDeck
					or params.grave_operation==Auxiliary.FMaterialToDeck
					or params.deck_operation==Auxiliary.FMaterialToDeck then
					Duel.SetOperationInfo(0,CATEGORY_TODECK,nil,1,tp,params.mat_location)
					e:SetCategory(e:GetCategory()|CATEGORY_TODECK)
				end
				if params.mat_location&LOCATION_DECK>0 then
					e:SetCategory(e:GetCategory()|CATEGORY_DECKDES)
				end
				if params.opinfo then
					params.opinfo(e,tp)
				end
			end
end
---
---@param params table
---@return function
function Auxiliary.FusionEffectUltimateOperation(params)
	return	function(e,tp,eg,ep,ev,re,r,rp)
				local chkf=tp
				local gc
				if params.include_this_card then
					gc=e:GetHandler()
					if gc:IsOnField() and gc:IsFacedown() or not gc:IsRelateToEffect(e) or gc:IsImmuneToEffect(e) then return end
				end
				local mgall,mgbase=Duel.GetFusionMaterial(tp,params.mat_location)
				local mgex=Group.CreateGroup()
				if params.get_extra_mat then mgex=params.get_extra_mat(e,tp,eg,ep,ev,re,r,rp) end
				mgall:Merge(mgex)
				mgbase:Merge(mgex)
				local mg1=mgall:Filter(Auxiliary.FusionEffectUltimateMatFilter,nil,e,tp,params.mat_filter)
					:Filter(Auxiliary.FusionEffectUltimateMatLocFilter,nil,e,tp,LOCATION_GRAVE,params.grave_filter)
					:Filter(Auxiliary.FusionEffectUltimateMatLocFilter,nil,e,tp,LOCATION_REMOVED,params.removed_filter)
					:Filter(Auxiliary.FusionEffectUltimateMatLocFilter,nil,e,tp,LOCATION_DECK,params.deck_filter)
					:Filter(Auxiliary.FusionEffectUltimateMatLocFilter,nil,e,tp,LOCATION_EXTRA,params.extra_filter)
				if gc then mg1:AddCard(gc) end
				Auxiliary.FMaterialBase=mgbase:Filter(Auxiliary.IsInGroup,nil,mg1)
				local sg1=Duel.GetMatchingGroup(Auxiliary.FusionEffectUltimateFilter,tp,LOCATION_EXTRA,0,nil,e,tp,mg1,chkf,{
					filter1=params.filter,
					gc=gc,
					checks=params,
					spsummon_nocheck=params.spsummon_nocheck
				})
				local mg2=nil
				local sg2=nil
				local ce=Duel.GetChainMaterial(tp)
				if ce then
					local fgroup=ce:GetTarget()
					mg2=fgroup(ce,e,tp):Filter(Auxiliary.FusionEffectUltimateMatFilter,nil,e,tp,params.mat_filter)
					local mf=ce:GetValue()
					sg2=Duel.GetMatchingGroup(Auxiliary.FusionEffectUltimateFilter,tp,LOCATION_EXTRA,0,nil,e,tp,mg2,chkf,{
						filter1=params.filter,
						filter2=mf,
						gc=gc,
						chain=params
					})
				end
				if sg1:GetCount()>0 or (sg2~=nil and sg2:GetCount()>0) then
					local sg=sg1:Clone()
					if sg2 then sg:Merge(sg2) end
					Duel.Hint(HINT_SELECTMSG,tp,HINTMSG_SPSUMMON)
					local tg=sg:Select(tp,1,1,nil)
					local tc=tg:GetFirst()
					local checks=fusion_effect_checks(params,e,tp,tc)
					if sg1:IsContains(tc) and (sg2==nil or not sg2:IsContains(tc) or ce and not Duel.SelectYesNo(tp,ce:GetDescription())) then
						local mat1=Auxiliary.WithFusionChecks(checks,Duel.SelectFusionMaterial,tp,tc,mg1,gc,chkf)
						tc:SetMaterial(mat1)
						if params.mat_operation2 then params.mat_operation2(e,tp,mat1) end
						if params.grave_operation~=params.mat_operation then
							local mat=mat1:Filter(Card.IsLocation,nil,LOCATION_GRAVE)
							mat1:Sub(mat)
							params.grave_operation(mat)
						end
						if params.removed_operation~=params.mat_operation then
							local mat=mat1:Filter(Card.IsLocation,nil,LOCATION_REMOVED)
							mat1:Sub(mat)
							params.removed_operation(mat)
						end
						if params.deck_operation~=params.mat_operation then
							local mat=mat1:Filter(Card.IsLocation,nil,LOCATION_DECK)
							mat1:Sub(mat)
							params.deck_operation(mat)
						end
						if params.extra_operation~=params.mat_operation then
							local mat=mat1:Filter(Card.IsLocation,nil,LOCATION_EXTRA)
							mat1:Sub(mat)
							params.extra_operation(mat)
						end
						params.mat_operation(mat1)
						Duel.BreakEffect()
						Duel.SpecialSummon(tc,SUMMON_TYPE_FUSION,tp,tp,params.spsummon_nocheck,false,POS_FACEUP)
					elseif ce and mg2 then
						local mat2=Auxiliary.WithFusionChecks(checks,Duel.SelectFusionMaterial,tp,tc,mg2,gc,chkf)
						local fop=ce:GetOperation()
						fop(ce,e,tp,tc,mat2)
					end
					tc:CompleteProcedure()
					if params.foperation then params.foperation(e,tp,tc) end
				end
				Auxiliary.FMaterialBase=nil
				if params.foperation2 then params.foperation2(e,tp,eg,ep,ev,re,r,rp) end
			end
end
function Auxiliary.AddFusionEffectProc(c,filter,mat_location,mat_filter,mat_operation,params)
	if params==nil then params={} end
	params.filter=filter
	params.mat_location=mat_location
	params.mat_filter=mat_filter
	params.mat_operation=mat_operation
	return Auxiliary.AddFusionEffectProcUltimate(c,params)
end

--Contact Fusion
function Auxiliary.AddContactFusionProcedure(c,filter,self_location,opponent_location,mat_operation,...)
	self_location=self_location or 0
	opponent_location=opponent_location or 0
	local operation_params={...}
	local e2=Effect.CreateEffect(c)
	e2:SetType(EFFECT_TYPE_FIELD)
	e2:SetCode(EFFECT_SPSUMMON_PROC)
	e2:SetProperty(EFFECT_FLAG_CANNOT_DISABLE+EFFECT_FLAG_UNCOPYABLE)
	e2:SetRange(LOCATION_EXTRA)
	e2:SetCondition(Auxiliary.ContactFusionCondition(filter,self_location,opponent_location))
	e2:SetTarget(Auxiliary.ContactFusionTarget(filter,self_location,opponent_location))
	e2:SetOperation(Auxiliary.ContactFusionOperation(mat_operation,operation_params))
	c:RegisterEffect(e2)
	return e2
end
function Auxiliary.ContactFusionMaterialFilter(c,fc,filter)
	return c:IsCanBeFusionMaterial(fc,SUMMON_TYPE_SPECIAL) and (not filter or filter(c,fc))
end
function Auxiliary.ContactFusionCondition(filter,self_location,opponent_location)
	return	function(e,c)
				if c==nil then return true end
				if c:IsType(TYPE_PENDULUM) and c:IsFaceup() then return false end
				local tp=c:GetControler()
				local mg=Duel.GetMatchingGroup(Auxiliary.ContactFusionMaterialFilter,tp,self_location,opponent_location,c,c,filter)
				return c:CheckFusionMaterial(mg,nil,tp|0x200)
			end
end
function Auxiliary.ContactFusionTarget(filter,self_location,opponent_location)
	return	function(e,tp,eg,ep,ev,re,r,rp,chk,c)
				local mg=Duel.GetMatchingGroup(Auxiliary.ContactFusionMaterialFilter,tp,self_location,opponent_location,c,c,filter)
				local g=Duel.SelectFusionMaterial(tp,c,mg,nil,tp|0x200)
				if #g>0 then
					g:KeepAlive()
					e:SetLabelObject(g)
					return true
				else return false end
			end
end
function Auxiliary.ContactFusionOperation(mat_operation,operation_params)
	return	function(e,tp,eg,ep,ev,re,r,rp,c)
				local g=e:GetLabelObject()
				c:SetMaterial(g)
				mat_operation(g,table.unpack(operation_params))
				g:DeleteGroup()
			end
end
--send to deck of contact fusion
function Auxiliary.ContactFusionSendToDeck(c)
	return	function(g)
				local cg=g:Filter(Card.IsFacedown,nil)
				if cg:GetCount()>0 then
					Duel.ConfirmCards(1-c:GetControler(),cg)
				end
				local hg=g:Filter(Card.IsLocation,nil,LOCATION_GRAVE+LOCATION_REMOVED)
				if hg:GetCount()>0 then
					Duel.HintSelection(hg)
				end
				Duel.SendtoDeck(g,nil,SEQ_DECKSHUFFLE,REASON_COST)
			end
end
Auxiliary.tdcfop=Auxiliary.ContactFusionSendToDeck

--Ritual Summon
function Auxiliary.AddRitualProcUltimate(c,filter,level_function,greater_or_equal,summon_location,grave_filter,mat_filter,pause,extra_operation,extra_target)
	summon_location=summon_location or LOCATION_HAND
	local e1=Effect.CreateEffect(c)
	e1:SetCategory(CATEGORY_SPECIAL_SUMMON)
	e1:SetType(EFFECT_TYPE_ACTIVATE)
	e1:SetCode(EVENT_FREE_CHAIN)
	e1:SetTarget(Auxiliary.RitualUltimateTarget(filter,level_function,greater_or_equal,summon_location,grave_filter,mat_filter,extra_target))
	e1:SetOperation(Auxiliary.RitualUltimateOperation(filter,level_function,greater_or_equal,summon_location,grave_filter,mat_filter,extra_operation))
	if not pause then
		c:RegisterEffect(e1)
	end
	return e1
end
---@param g Group
---@param c Card
---@param lv integer
---@return boolean
function Auxiliary.RitualCheckGreater(g,c,lv)
	Duel.SetSelectedCard(g)
	return g:CheckWithSumGreater(Card.GetRitualLevel,lv,c)
end
---@param g Group
---@param c Card
---@param lv integer
---@return boolean
function Auxiliary.RitualCheckEqual(g,c,lv)
	return g:CheckWithSumEqual(Card.GetRitualLevel,lv,#g,#g,c)
end
---@param g Group
---@param tp integer
---@param c Card
---@param lv integer
---@param greater_or_equal string
---|"'Greater'"
---|"'Equal'"
---@return boolean
function Auxiliary.RitualCheck(g,tp,c,lv,greater_or_equal)
	-- Check if there's space to summon
	if c:IsLocation(LOCATION_EXTRA) then
		if Duel.GetLocationCountFromEx(tp,tp,g,c)<=0 then
			return false
		end
	else
		if Duel.GetMZoneCount(tp,g,tp)<=0 then
			return false
		end
	end
	return Auxiliary["RitualCheck"..greater_or_equal](g,c,lv) and (not c.mat_group_check or c.mat_group_check(g,tp))
		and (not Auxiliary.RCheckAdditional or Auxiliary.RCheckAdditional(tp,g,c))
end
function Auxiliary.RitualCheckAdditionalLevel(c,rc)
	local raw_level=c:GetRitualLevel(rc)
	local lv1=raw_level&0xffff
	local lv2=raw_level>>16
	if lv2>0 then
		return math.min(lv1,lv2)
	else
		return lv1
	end
end
function Auxiliary.RitualCheckAdditional(c,lv,greater_or_equal)
	local check
	if greater_or_equal=="Equal" then
		check=function(g)
					return (not Auxiliary.RGCheckAdditional or Auxiliary.RGCheckAdditional(g)) and g:GetSum(Auxiliary.RitualCheckAdditionalLevel,c)<=lv
				end
	else
		check=function(g,ec)
					if ec then
						return (not Auxiliary.RGCheckAdditional or Auxiliary.RGCheckAdditional(g,ec)) and g:GetSum(Auxiliary.RitualCheckAdditionalLevel,c)-Auxiliary.RitualCheckAdditionalLevel(ec,c)<=lv
					else
						return not Auxiliary.RGCheckAdditional or Auxiliary.RGCheckAdditional(g)
					end
				end
	end
	procedure_checks[check]=c
	return check
end
function Auxiliary.RitualChecks(rc,lv,kind)
	local key=Auxiliary.RitualClassifier(rc,Card.GetRitualLevel)
	return {check=Auxiliary.RitualCheckAdditional(rc,lv,kind),check_classifier=key,
		goal=Auxiliary.RitualCheck,goal_classifier=key}
end
function Auxiliary.RitualUltimateFilter(c,filter,e,tp,m1,m2,level_function,greater_or_equal,chk)
	if bit.band(c:GetType(),0x81)~=0x81 or (filter and not filter(c,e,tp,chk)) or not c:IsCanBeSpecialSummoned(e,SUMMON_TYPE_RITUAL,tp,false,true) then return false end
	local mg=m1:Filter(Card.IsCanBeRitualMaterial,c,c)
	if m2 then
		mg:Merge(m2)
	end
	if c.mat_filter then
		mg=mg:Filter(c.mat_filter,c,tp)
	else
		mg:RemoveCard(c)
	end
	local lv=level_function(c)
	return mg:CheckSubGroup(Auxiliary.RitualChecks(c,lv,greater_or_equal),1,lv,tp,c,lv,greater_or_equal)
end
function Auxiliary.RitualExtraFilter(c,f)
	return c:GetLevel()>0 and f(c) and c:IsType(TYPE_MONSTER) and c:IsAbleToRemove()
end
function Auxiliary.RitualUltimateTarget(filter,level_function,greater_or_equal,summon_location,grave_filter,mat_filter,extra_target)
	return	function(e,tp,eg,ep,ev,re,r,rp,chk)
				if chk==0 then
					local mg=Duel.GetRitualMaterial(tp)
					if mat_filter then mg=mg:Filter(mat_filter,nil,e,tp,true) end
					local exg=nil
					if grave_filter then
						exg=Duel.GetMatchingGroup(Auxiliary.RitualExtraFilter,tp,LOCATION_GRAVE,0,nil,grave_filter)
					end
					return Duel.IsExistingMatchingCard(Auxiliary.RitualUltimateFilter,tp,summon_location,0,1,nil,filter,e,tp,mg,exg,level_function,greater_or_equal,true)
				end
				Duel.SetOperationInfo(0,CATEGORY_SPECIAL_SUMMON,nil,1,tp,summon_location)
				if grave_filter then
					Duel.SetOperationInfo(0,CATEGORY_REMOVE,nil,0,tp,LOCATION_GRAVE)
				end
				if extra_target then
					extra_target(e,tp,eg,ep,ev,re,r,rp)
				end
			end
end
function Auxiliary.RitualUltimateOperation(filter,level_function,greater_or_equal,summon_location,grave_filter,mat_filter,extra_operation)
	return	function(e,tp,eg,ep,ev,re,r,rp)
				::RitualUltimateSelectStart::
				local mg=Duel.GetRitualMaterial(tp)
				if mat_filter then mg=mg:Filter(mat_filter,nil,e,tp) end
				local exg=nil
				if grave_filter then
					exg=Duel.GetMatchingGroup(Auxiliary.RitualExtraFilter,tp,LOCATION_GRAVE,0,nil,grave_filter)
				end
				Duel.Hint(HINT_SELECTMSG,tp,HINTMSG_SPSUMMON)
				local tg=Duel.SelectMatchingCard(tp,Auxiliary.NecroValleyFilter(Auxiliary.RitualUltimateFilter),tp,summon_location,0,1,1,nil,filter,e,tp,mg,exg,level_function,greater_or_equal)
				local tc=tg:GetFirst()
				local mat
				if tc then
					mg=mg:Filter(Card.IsCanBeRitualMaterial,tc,tc)
					if exg then
						mg:Merge(exg)
					end
					if tc.mat_filter then
						mg=mg:Filter(tc.mat_filter,tc,tp)
					else
						mg:RemoveCard(tc)
					end
					Duel.Hint(HINT_SELECTMSG,tp,HINTMSG_RELEASE)
					local lv=level_function(tc)
					mat=mg:SelectSubGroup(tp,Auxiliary.RitualChecks(tc,lv,greater_or_equal),true,1,lv,tp,tc,lv,greater_or_equal)
					if not mat then goto RitualUltimateSelectStart end
					tc:SetMaterial(mat)
					Duel.ReleaseRitualMaterial(mat)
					Duel.BreakEffect()
					Duel.SpecialSummon(tc,SUMMON_TYPE_RITUAL,tp,tp,false,true,POS_FACEUP)
					tc:CompleteProcedure()
				end
				if extra_operation then
					extra_operation(e,tp,eg,ep,ev,re,r,rp,tc,mat)
				end
			end
end
--Ritual Summon, geq fixed lv
function Auxiliary.AddRitualProcGreater(c,filter,summon_location,grave_filter,mat_filter,pause,extra_operation,extra_target)
	return Auxiliary.AddRitualProcUltimate(c,filter,Card.GetOriginalLevel,"Greater",summon_location,grave_filter,mat_filter,pause,extra_operation,extra_target)
end
function Auxiliary.AddRitualProcGreaterCode(c,code1,summon_location,grave_filter,mat_filter,pause,extra_operation,extra_target)
	Auxiliary.AddCodeList(c,code1)
	return Auxiliary.AddRitualProcGreater(c,Auxiliary.FilterBoolFunction(Card.IsCode,code1),summon_location,grave_filter,mat_filter,pause,extra_operation,extra_target)
end
--Ritual Summon, equal to fixed lv
function Auxiliary.AddRitualProcEqual(c,filter,summon_location,grave_filter,mat_filter,pause,extra_operation,extra_target)
	return Auxiliary.AddRitualProcUltimate(c,filter,Card.GetOriginalLevel,"Equal",summon_location,grave_filter,mat_filter,pause,extra_operation,extra_target)
end
function Auxiliary.AddRitualProcEqualCode(c,code1,summon_location,grave_filter,mat_filter,pause,extra_operation,extra_target)
	Auxiliary.AddCodeList(c,code1)
	return Auxiliary.AddRitualProcEqual(c,Auxiliary.FilterBoolFunction(Card.IsCode,code1),summon_location,grave_filter,mat_filter,pause,extra_operation,extra_target)
end
--Ritual Summon, equal to monster lv
function Auxiliary.AddRitualProcEqual2(c,filter,summon_location,grave_filter,mat_filter,pause,extra_operation,extra_target)
	return Auxiliary.AddRitualProcUltimate(c,filter,Card.GetLevel,"Equal",summon_location,grave_filter,mat_filter,pause,extra_operation,extra_target)
end
function Auxiliary.AddRitualProcEqual2Code(c,code1,summon_location,grave_filter,mat_filter,pause,extra_operation,extra_target)
	Auxiliary.AddCodeList(c,code1)
	return Auxiliary.AddRitualProcEqual2(c,Auxiliary.FilterBoolFunction(Card.IsCode,code1),summon_location,grave_filter,mat_filter,pause,extra_operation,extra_target)
end
function Auxiliary.AddRitualProcEqual2Code2(c,code1,code2,summon_location,grave_filter,mat_filter,pause,extra_operation,extra_target)
	Auxiliary.AddCodeList(c,code1,code2)
	return Auxiliary.AddRitualProcEqual2(c,Auxiliary.FilterBoolFunction(Card.IsCode,code1,code2),summon_location,grave_filter,mat_filter,pause,extra_operation,extra_target)
end
--Ritual Summon, geq monster lv
function Auxiliary.AddRitualProcGreater2(c,filter,summon_location,grave_filter,mat_filter,pause,extra_operation,extra_target)
	return Auxiliary.AddRitualProcUltimate(c,filter,Card.GetLevel,"Greater",summon_location,grave_filter,mat_filter,pause,extra_operation,extra_target)
end
function Auxiliary.AddRitualProcGreater2Code(c,code1,summon_location,grave_filter,mat_filter,pause,extra_operation,extra_target)
	Auxiliary.AddCodeList(c,code1)
	return Auxiliary.AddRitualProcGreater2(c,Auxiliary.FilterBoolFunction(Card.IsCode,code1),summon_location,grave_filter,mat_filter,pause,extra_operation,extra_target)
end
function Auxiliary.AddRitualProcGreater2Code2(c,code1,code2,summon_location,grave_filter,mat_filter,pause,extra_operation,extra_target)
	Auxiliary.AddCodeList(c,code1,code2)
	return Auxiliary.AddRitualProcGreater2(c,Auxiliary.FilterBoolFunction(Card.IsCode,code1,code2),summon_location,grave_filter,mat_filter,pause,extra_operation,extra_target)
end

--Pendulum Summon
--add procedure to Pendulum monster, also allows registeration of activation effect
function Auxiliary.EnablePendulumAttribute(c,reg)
	if not Auxiliary.PendulumChecklist then
		Auxiliary.PendulumChecklist=0
		local ge1=Effect.CreateEffect(c)
		ge1:SetType(EFFECT_TYPE_FIELD+EFFECT_TYPE_CONTINUOUS)
		ge1:SetCode(EVENT_PHASE_START+PHASE_DRAW)
		ge1:SetOperation(Auxiliary.PendulumReset)
		Duel.RegisterEffect(ge1,0)
	end
	local e1=Effect.CreateEffect(c)
	e1:SetDescription(1163)
	e1:SetType(EFFECT_TYPE_FIELD)
	e1:SetCode(EFFECT_SPSUMMON_PROC_G)
	e1:SetProperty(EFFECT_FLAG_CANNOT_DISABLE+EFFECT_FLAG_UNCOPYABLE)
	e1:SetRange(LOCATION_PZONE)
	e1:SetCondition(Auxiliary.PendCondition)
	e1:SetOperation(Auxiliary.PendOperation)
	e1:SetValue(SUMMON_TYPE_PENDULUM)
	c:RegisterEffect(e1)
	--register by default
	if reg==nil or reg then
		local e2=Effect.CreateEffect(c)
		e2:SetDescription(1160)
		e2:SetType(EFFECT_TYPE_ACTIVATE)
		e2:SetCode(EVENT_FREE_CHAIN)
		e2:SetRange(LOCATION_HAND)
		c:RegisterEffect(e2)
	end
end
function Auxiliary.PendulumReset(e,tp,eg,ep,ev,re,r,rp)
	Auxiliary.PendulumChecklist=0
end
function Auxiliary.PConditionExtraFilterSpecific(c,e,tp,lscale,rscale,te)
	if not te then return true end
	local f=te:GetValue()
	return not f or f(te,c,e,tp,lscale,rscale)
end
function Auxiliary.PConditionExtraFilter(c,e,tp,lscale,rscale,eset)
	for _,te in ipairs(eset) do
		if Auxiliary.PConditionExtraFilterSpecific(c,e,tp,lscale,rscale,te) then return true end
	end
	return false
end
function Auxiliary.PConditionFilter(c,e,tp,lscale,rscale,eset)
	local lv=0
	if c.pendulum_level then
		lv=c.pendulum_level
	else
		lv=c:GetLevel()
	end
	local bool=Auxiliary.PendulumSummonableBool(c)
	return (c:IsLocation(LOCATION_HAND) or (c:IsFaceup() and c:IsType(TYPE_PENDULUM)))
		and lv>lscale and lv<rscale and c:IsCanBeSpecialSummoned(e,SUMMON_TYPE_PENDULUM,tp,bool,bool)
		and not c:IsForbidden()
		and (Auxiliary.PendulumChecklist&(0x1<<tp)==0 or Auxiliary.PConditionExtraFilter(c,e,tp,lscale,rscale,eset))
end
function Auxiliary.PendCondition(e,c,og)
	if c==nil then return true end
	local tp=c:GetControler()
	local eset={Duel.IsPlayerAffectedByEffect(tp,EFFECT_EXTRA_PENDULUM_SUMMON)}
	if Auxiliary.PendulumChecklist&(0x1<<tp)~=0 and #eset==0 then return false end
	local rpz=Duel.GetFieldCard(tp,LOCATION_PZONE,1)
	if rpz==nil or c==rpz then return false end
	local lscale=c:GetLeftScale()
	local rscale=rpz:GetRightScale()
	if lscale>rscale then lscale,rscale=rscale,lscale end
	local loc=0
	if Duel.GetLocationCount(tp,LOCATION_MZONE)>0 then loc=loc+LOCATION_HAND end
	if Duel.GetLocationCountFromEx(tp,tp,nil,TYPE_PENDULUM)>0 then loc=loc+LOCATION_EXTRA end
	if loc==0 then return false end
	local g=nil
	if og then
		g=og:Filter(Card.IsLocation,nil,loc)
	else
		g=Duel.GetFieldGroup(tp,loc,0)
	end
	return g:IsExists(Auxiliary.PConditionFilter,1,nil,e,tp,lscale,rscale,eset)
end
function Auxiliary.PendOperationCheck(ft1,ft2,ft)
	local check=function(g)
				local exg=g:Filter(Card.IsLocation,nil,LOCATION_EXTRA)
				local mg=g-exg
				return #g<=ft and #exg<=ft2 and #mg<=ft1
			end
	procedure_checks[check]=Auxiliary.PendClassifier
	return check
end
function Auxiliary.PendOperation(e,tp,eg,ep,ev,re,r,rp,c,sg,og)
	local rpz=Duel.GetFieldCard(tp,LOCATION_PZONE,1)
	local lscale=c:GetLeftScale()
	local rscale=rpz:GetRightScale()
	if lscale>rscale then lscale,rscale=rscale,lscale end
	local eset={Duel.IsPlayerAffectedByEffect(tp,EFFECT_EXTRA_PENDULUM_SUMMON)}
	local tg=nil
	local loc=0
	local ft1=Duel.GetLocationCount(tp,LOCATION_MZONE)
	local ft2=Duel.GetLocationCountFromEx(tp,tp,nil,TYPE_PENDULUM)
	local ft=Duel.GetUsableMZoneCount(tp)
	local ect=c29724053 and Duel.IsPlayerAffectedByEffect(tp,29724053) and c29724053[tp]
	if ect and ect<ft2 then ft2=ect end
	if Duel.IsPlayerAffectedByEffect(tp,59822133) then
		if ft1>0 then ft1=1 end
		if ft2>0 then ft2=1 end
		ft=1
	end
	if ft1>0 then loc=loc|LOCATION_HAND end
	if ft2>0 then loc=loc|LOCATION_EXTRA end
	if og then
		tg=og:Filter(Card.IsLocation,nil,loc):Filter(Auxiliary.PConditionFilter,nil,e,tp,lscale,rscale,eset)
	else
		tg=Duel.GetMatchingGroup(Auxiliary.PConditionFilter,tp,loc,0,nil,e,tp,lscale,rscale,eset)
	end
	local ce=nil
	local b1=Auxiliary.PendulumChecklist&(0x1<<tp)==0
	local b2=#eset>0
	if b1 and b2 then
		local options={1163}
		for _,te in ipairs(eset) do
			table.insert(options,te:GetDescription())
		end
		local op=Duel.SelectOption(tp,table.unpack(options))
		if op>0 then
			ce=eset[op]
		end
	elseif b2 and not b1 then
		local options={}
		for _,te in ipairs(eset) do
			table.insert(options,te:GetDescription())
		end
		local op=Duel.SelectOption(tp,table.unpack(options))
		ce=eset[op+1]
	end
	if ce then
		tg=tg:Filter(Auxiliary.PConditionExtraFilterSpecific,nil,e,tp,lscale,rscale,ce)
	end
	Duel.Hint(HINT_SELECTMSG,tp,HINTMSG_SPSUMMON)
	local checks={check=Auxiliary.PendOperationCheck(ft1,ft2,ft),check_classifier=Auxiliary.PendClassifier}
	local g=tg:SelectSubGroup(tp,checks,true,1,math.min(#tg,ft))
	if not g then return end
	if ce then
		Duel.Hint(HINT_CARD,0,ce:GetOwner():GetOriginalCode())
		ce:UseCountLimit(tp)
	else
		Auxiliary.PendulumChecklist=Auxiliary.PendulumChecklist|(0x1<<tp)
	end
	sg:Merge(g)
	Duel.HintSelection(Group.FromCards(c))
	Duel.HintSelection(Group.FromCards(rpz))
end
--enable revive limit for monsters that are also pendulum sumonable from certain locations (Odd-Eyes Revolution Dragon)
function Auxiliary.EnableReviveLimitPendulumSummonable(c, loc)
	if c:IsStatus(STATUS_COPYING_EFFECT) then return end
	c:EnableReviveLimit()
	local mt=getmetatable(c)
	if loc==nil then loc=0xff end
	mt.psummonable_location=loc
	--complete procedure on pendulum summon success
	local e1=Effect.CreateEffect(c)
	e1:SetProperty(EFFECT_FLAG_CANNOT_DISABLE+EFFECT_FLAG_UNCOPYABLE)
	e1:SetType(EFFECT_TYPE_SINGLE+EFFECT_TYPE_CONTINUOUS)
	e1:SetCode(EVENT_SPSUMMON_SUCCESS)
	e1:SetOperation(Auxiliary.PSSCompleteProcedure)
	c:RegisterEffect(e1)
end
function Auxiliary.PendulumSummonableBool(c)
	return c.psummonable_location~=nil and c:GetLocation()&c.psummonable_location>0
end
function Auxiliary.PSSCompleteProcedure(e,tp,eg,ep,ev,re,r,rp)
	local c=e:GetHandler()
	if c:IsSummonType(SUMMON_TYPE_PENDULUM) then
		c:CompleteProcedure()
	end
end

---Link Summon
---@param c Card
---@param f function|nil
---@param min integer
---@param max? integer
---@param gf? function|table Optional goal or {check,check_classifier,goal,goal_classifier}
---@return Effect
function Auxiliary.AddLinkProcedure(c,f,min,max,gf)
	if max==nil then max=c:GetLink() end
	local e1=Effect.CreateEffect(c)
	e1:SetDescription(1166)
	e1:SetType(EFFECT_TYPE_FIELD)
	e1:SetCode(EFFECT_SPSUMMON_PROC)
	e1:SetProperty(EFFECT_FLAG_CANNOT_DISABLE+EFFECT_FLAG_UNCOPYABLE)
	e1:SetRange(LOCATION_EXTRA)
	e1:SetCondition(Auxiliary.LinkCondition(f,min,max,gf))
	e1:SetTarget(Auxiliary.LinkTarget(f,min,max,gf))
	e1:SetOperation(Auxiliary.LinkOperation(f,min,max,gf))
	e1:SetValue(SUMMON_TYPE_LINK)
	c:RegisterEffect(e1)
	return e1
end
function Auxiliary.LConditionFilter(c,f,lc,e)
	return (c:IsFaceup() or not c:IsOnField() or e:IsHasProperty(EFFECT_FLAG_SET_AVAILABLE))
		and c:IsCanBeLinkMaterial(lc) and (not f or f(c))
end
function Auxiliary.LExtraFilter(c,f,lc,tp)
	if c:IsOnField() and c:IsFacedown() then return false end
	if not c:IsCanBeLinkMaterial(lc) or f and not f(c) then return false end
	local le={c:IsHasEffect(EFFECT_EXTRA_LINK_MATERIAL,tp)}
	for _,te in pairs(le) do
		local tf=te:GetValue()
		local related,valid=tf(te,lc,nil,c,tp)
		if related then return true end
	end
	return false
end
function Auxiliary.GetLinkCount(c)
	if c:IsLinkType(TYPE_LINK) and c:GetLink()>1 then
		return 1+0x10000*c:GetLink()
	else return 1 end
end
function Auxiliary.GetLinkMaterials(tp,f,lc,e)
	local mg=Duel.GetMatchingGroup(Auxiliary.LConditionFilter,tp,LOCATION_MZONE,0,nil,f,lc,e)
	local mg2=Duel.GetMatchingGroup(Auxiliary.LExtraFilter,tp,LOCATION_HAND+LOCATION_SZONE,LOCATION_ONFIELD,nil,f,lc,tp)
	if mg2:GetCount()>0 then mg:Merge(mg2) end
	return mg
end
function Auxiliary.LCheckOtherMaterial(c,mg,lc,tp)
	local le={c:IsHasEffect(EFFECT_EXTRA_LINK_MATERIAL,tp)}
	local res1=false
	local res2=true
	for _,te in pairs(le) do
		local f=te:GetValue()
		local related,valid=f(te,lc,mg,c,tp)
		if related then res2=false end
		if related and valid then res1=true end
	end
	return res1 or res2
end
function Auxiliary.LUncompatibilityFilter(c,sg,lc,tp)
	local mg=sg:Filter(Auxiliary.TRUE,c)
	return not Auxiliary.LCheckOtherMaterial(c,mg,lc,tp)
end
function Auxiliary.LCheckGoal(sg,tp,lc,gf,lmat)
	if type(gf)=="table" then gf=gf.goal end
	return sg:CheckWithSumEqual(Auxiliary.GetLinkCount,lc:GetLink(),#sg,#sg)
		and Duel.GetLocationCountFromEx(tp,tp,sg,lc)>0 and (not gf or gf(sg,lc,tp))
		and not sg:IsExists(Auxiliary.LUncompatibilityFilter,1,nil,sg,lc,tp)
		and (not lmat or sg:IsContains(lmat))
end
function Auxiliary.LExtraMaterialCount(mg,lc,tp)
	for tc in Auxiliary.Next(mg) do
		local le={tc:IsHasEffect(EFFECT_EXTRA_LINK_MATERIAL,tp)}
		for _,te in pairs(le) do
			local sg=mg:Filter(Auxiliary.TRUE,tc)
			local f=te:GetValue()
			local related,valid=f(te,lc,sg,tc,tp)
			if related and valid then
				te:UseCountLimit(tp)
			end
		end
	end
end
function Auxiliary.LinkCondition(f,minct,maxct,gf)
	return	function(e,c,og,lmat,min,max)
				if c==nil then return true end
				if c:IsType(TYPE_PENDULUM) and c:IsFaceup() then return false end
				local minc=minct
				local maxc=maxct
				if min then
					if min>minc then minc=min end
					if max<maxc then maxc=max end
					if minc>maxc then return false end
				end
				local tp=c:GetControler()
				local mg=nil
				if og then
					mg=og:Filter(Auxiliary.LConditionFilter,nil,f,c,e)
				else
					mg=Auxiliary.GetLinkMaterials(tp,f,c,e)
				end
				if lmat~=nil then
					if not Auxiliary.LConditionFilter(lmat,f,c,e) then return false end
					mg:AddCard(lmat)
				end
				local fg=Duel.GetMustMaterial(tp,EFFECT_MUST_BE_LMATERIAL)
				if fg:IsExists(Auxiliary.MustMaterialCounterFilter,1,nil,mg) then return false end
				Duel.SetSelectedCard(fg)
				return mg:CheckSubGroup(material_group(mg,fg,gf,true,lmat,Auxiliary.LCheckGoal),minc,maxc,tp,c,gf,lmat)
			end
end
function Auxiliary.LinkTarget(f,minct,maxct,gf)
	return	function(e,tp,eg,ep,ev,re,r,rp,chk,c,og,lmat,min,max)
				local minc=minct
				local maxc=maxct
				if min then
					if min>minc then minc=min end
					if max<maxc then maxc=max end
					if minc>maxc then return false end
				end
				local mg=nil
				if og then
					mg=og:Filter(Auxiliary.LConditionFilter,nil,f,c,e)
				else
					mg=Auxiliary.GetLinkMaterials(tp,f,c,e)
				end
				if lmat~=nil then
					if not Auxiliary.LConditionFilter(lmat,f,c,e) then return false end
					mg:AddCard(lmat)
				end
				local fg=Duel.GetMustMaterial(tp,EFFECT_MUST_BE_LMATERIAL)
				Duel.Hint(HINT_SELECTMSG,tp,HINTMSG_LMATERIAL)
				local cancel=Duel.IsSummonCancelable()
				Duel.SetSelectedCard(fg)
				local sg=mg:SelectSubGroup(tp,material_group(mg,fg,gf,true,lmat,Auxiliary.LCheckGoal),cancel,minc,maxc,tp,c,gf,lmat)
				if sg then
					sg:KeepAlive()
					e:SetLabelObject(sg)
					return true
				else return false end
			end
end
function Auxiliary.LinkOperation(f,minct,maxct,gf)
	return	function(e,tp,eg,ep,ev,re,r,rp,c,og,lmat,min,max)
				local g=e:GetLabelObject()
				c:SetMaterial(g)
				Auxiliary.LExtraMaterialCount(g,c,tp)
				Duel.SendtoGrave(g,REASON_MATERIAL+REASON_LINK)
				g:DeleteGroup()
			end
end

--Must use X as material
function Auxiliary.MustMaterialCheck(v,tp,code)
	if code==EFFECT_MUST_BE_SMATERIAL and not Auxiliary.SynchroRequireCheck(tp,v) then return false end
	local g=Duel.GetMustMaterial(tp,code)
	if not v then
		if code==EFFECT_MUST_BE_XMATERIAL and Duel.IsPlayerAffectedByEffect(tp,67120578) then return false end
		return #g==0
	end
	return Duel.CheckMustMaterial(tp,v,code)
end
function Auxiliary.MustMaterialCounterFilter(c,g)
	return not g:IsContains(c)
end

--Synchro Summon must use a monster that meets f as material (リペア・ジェネクス・コントローラー)

--requirements of each player cached during SynMix material checks; non-nil also lifts the material limit fallback
Auxiliary.SynchroRequireState={}

---@param c Card
---@param tp integer
---@param f fun(c:Card):boolean
---@param reset integer
function Auxiliary.RegisterSynchroMaterialRequire(c,tp,f,reset)
	local e1=Effect.CreateEffect(c)
	e1:SetType(EFFECT_TYPE_FIELD)
	e1:SetCode(EFFECT_CANNOT_SPECIAL_SUMMON)
	e1:SetProperty(EFFECT_FLAG_PLAYER_TARGET)
	e1:SetTargetRange(1,0)
	e1:SetTarget(Auxiliary.SynchroRequireSummonLimit)
	e1:SetReset(reset)
	Duel.RegisterEffect(e1,tp)
	--fallback for the synchro procedures checked by the core (AddSynchroProcedure): the tuner must meet f
	local e2=Effect.CreateEffect(c)
	e2:SetType(EFFECT_TYPE_FIELD)
	e2:SetCode(EFFECT_CANNOT_BE_SYNCHRO_MATERIAL)
	e2:SetProperty(EFFECT_FLAG_IGNORE_RANGE+EFFECT_FLAG_IGNORE_IMMUNE)
	e2:SetTarget(Auxiliary.SynchroRequireTunerLimit(f))
	e2:SetValue(Auxiliary.SynchroRequireMaterialLimit)
	e2:SetReset(reset)
	Duel.RegisterEffect(e2,tp)
	local e3=Effect.CreateEffect(c)
	e3:SetType(EFFECT_TYPE_FIELD)
	e3:SetCode(EFFECT_SYNCHRO_MATERIAL_REQUIRE)
	e3:SetProperty(EFFECT_FLAG_PLAYER_TARGET)
	e3:SetTargetRange(1,0)
	e3:SetValue(f)
	e3:SetReset(reset)
	Duel.RegisterEffect(e3,tp)
end
function Auxiliary.SynchroRequireSummonLimit(e,c,sump,sumtype,sumpos,targetp,se)
	return c:IsLocation(LOCATION_EXTRA) and sumtype&SUMMON_TYPE_SYNCHRO~=SUMMON_TYPE_SYNCHRO
end
--tuners that don't meet f
function Auxiliary.SynchroRequireTunerLimit(f)
	return	function(e,c)
				return c:IsType(TYPE_TUNER) and not f(c)
			end
end
function Auxiliary.SynchroRequireMaterialLimit(e,sc)
	local tp=e:GetHandlerPlayer()
	return sc:GetControler()==tp and Auxiliary.SynchroRequireState[tp]==nil
end
---@param g Group|nil
function Auxiliary.SynchroRequireCheck(tp,g)
	local reqs=Auxiliary.SynchroRequireState[tp] or {Duel.IsPlayerAffectedByEffect(tp,EFFECT_SYNCHRO_MATERIAL_REQUIRE)}
	for _,te in ipairs(reqs) do
		if not g or not g:IsExists(te:GetValue(),1,nil) then return false end
	end
	return true
end

--Summon Condition
--sp_summon condition for fusion monster
function Auxiliary.fuslimit(e,se,sp,st)
	return st&SUMMON_TYPE_FUSION==SUMMON_TYPE_FUSION
end
--sp_summon condition for ritual monster
function Auxiliary.ritlimit(e,se,sp,st)
	return st&SUMMON_TYPE_RITUAL==SUMMON_TYPE_RITUAL
end
--sp_summon condition for synchro monster
function Auxiliary.synlimit(e,se,sp,st)
	return st&SUMMON_TYPE_SYNCHRO==SUMMON_TYPE_SYNCHRO
end
--sp_summon condition for xyz monster
function Auxiliary.xyzlimit(e,se,sp,st)
	return st&SUMMON_TYPE_XYZ==SUMMON_TYPE_XYZ
end
--sp_summon condition for pendulum monster
function Auxiliary.penlimit(e,se,sp,st)
	return st&SUMMON_TYPE_PENDULUM==SUMMON_TYPE_PENDULUM
end
--sp_summon condition for link monster
function Auxiliary.linklimit(e,se,sp,st)
	return st&SUMMON_TYPE_LINK==SUMMON_TYPE_LINK
end
--sp_summon condition for /Assault Mode
function Auxiliary.AssaultModeLimit(e,se,sp,st)
	return st==SUMMON_TYPE_SPECIAL+SUMMON_VALUE_ASSAULT_MODE or se:GetHandler():IsCode(80280737)
end
--sp_summon condition for Masked HERO
function Auxiliary.MaskChangeLimit(e,se,sp,st)
	return st==SUMMON_TYPE_SPECIAL+SUMMON_VALUE_MASK_CHANGE or se:GetHandler():IsCode(21143940)
end
--sp_summon condition for Evil HERO
function Auxiliary.DarkFusionLimit(e,se,sp,st)
	return se:GetHandler():IsCode(94820406)
		or st==SUMMON_VALUE_DARK_FUSION
		or (Duel.IsPlayerAffectedByEffect(sp,72043279) and st&SUMMON_TYPE_FUSION==SUMMON_TYPE_FUSION)
end
--sp_summon condition for Fossil
function Auxiliary.FossilFusionLimit(e,se,sp,st)
	return st==SUMMON_VALUE_FOSSIL_FUSION or se:GetHandler():IsCode(59419719)
		or not e:GetHandler():IsLocation(LOCATION_EXTRA)
end
