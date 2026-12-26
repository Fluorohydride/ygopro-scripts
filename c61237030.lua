--時空鎖
local s,id,o=GetID()
function s.initial_effect(c)
	--Activate
	local e1=Effect.CreateEffect(c)
	e1:SetDescription(aux.Stringid(id,0))
	e1:SetCategory(CATEGORY_REMOVE)
	e1:SetType(EFFECT_TYPE_ACTIVATE)
	e1:SetCode(EVENT_BE_BATTLE_TARGET)
	e1:SetCondition(s.condition)
	e1:SetTarget(s.target)
	e1:SetOperation(s.activate)
	c:RegisterEffect(e1)
	--disable
	local e2=Effect.CreateEffect(c)
	e2:SetType(EFFECT_TYPE_FIELD+EFFECT_TYPE_CONTINUOUS)
	e2:SetCode(EVENT_CHAIN_SOLVING)
	e2:SetRange(LOCATION_SZONE)
	e2:SetCondition(s.discon)
	e2:SetOperation(s.disop)
	c:RegisterEffect(e2)
	--search
	local e3=Effect.CreateEffect(c)
	e3:SetDescription(aux.Stringid(id,2))
	e3:SetCategory(CATEGORY_TOHAND+CATEGORY_SEARCH)
	e3:SetType(EFFECT_TYPE_FIELD+EFFECT_TYPE_TRIGGER_O)
	e3:SetCode(EVENT_PREDRAW)
	e3:SetCountLimit(1)
	e3:SetRange(LOCATION_SZONE)
	e3:SetCondition(s.thcon)
	e3:SetCost(s.thcost)
	e3:SetTarget(s.thtg)
	e3:SetOperation(s.thop)
	c:RegisterEffect(e3)
end
function s.condition(e,tp,eg,ep,ev,re,r,rp)
	local tc=eg:GetFirst()
	return tc and tc:IsControler(tp)
end
function s.target(e,tp,eg,ep,ev,re,r,rp,chk)
	local a=Duel.GetAttacker()
	local d=a:GetBattleTarget()
	if chk==0 then return a:IsAbleToRemove(tp,POS_FACEUP,REASON_EFFECT) and d:IsAbleToRemove(tp,POS_FACEUP,REASON_EFFECT) end
	local c=e:GetHandler()
	c:SetTurnCounter(0)
	--destroy
	local e1=Effect.CreateEffect(c)
	e1:SetType(EFFECT_TYPE_FIELD+EFFECT_TYPE_CONTINUOUS)
	e1:SetProperty(EFFECT_FLAG_CANNOT_DISABLE)
	e1:SetCode(EVENT_PHASE+PHASE_STANDBY)
	e1:SetCountLimit(1)
	e1:SetRange(LOCATION_SZONE)
	e1:SetCondition(s.descon)
	e1:SetOperation(s.desop)
	e1:SetReset(RESET_EVENT+RESETS_STANDARD+RESET_PHASE+PHASE_STANDBY+RESET_OPPO_TURN,2)
	c:RegisterEffect(e1)
end
function s.descon(e,tp,eg,ep,ev,re,r,rp)
	return tp~=Duel.GetTurnPlayer()
end
function s.desop(e,tp,eg,ep,ev,re,r,rp)
	local c=e:GetHandler()
	local ct=c:GetTurnCounter()
	ct=ct+1
	c:SetTurnCounter(ct)
	if ct==2 then
		Duel.Destroy(c,REASON_RULE)
	end
end
function s.activate(e,tp,eg,ep,ev,re,r,rp)
	local c=e:GetHandler()
	local a=Duel.GetAttacker()
	if not a then return end
	local d=Duel.GetAttackTarget()
	local turn=Duel.GetTurnCount()
	local ac=a:GetAttackAnnouncedCount()
	local afid=a:GetRealFieldID()
	local dfid=d and d:GetRealFieldID() or 0
	local g=s.battlers(turn,ac,afid,dfid)
	if g:GetCount()==0 then return end
	--remove
	--the return of a monster it banishes checks it: kept to the End Phase of the 4th turn from now, after the last return
	local e1=Effect.CreateEffect(c)
	e1:SetType(EFFECT_TYPE_FIELD+EFFECT_TYPE_CONTINUOUS)
	e1:SetCode(EVENT_BATTLED)
	e1:SetLabel(c:GetFieldID(),turn,ac,afid,dfid)
	e1:SetCondition(s.rmcon)
	e1:SetOperation(s.rmop)
	e1:SetReset(RESET_PHASE+PHASE_END,5)
	Duel.RegisterEffect(e1,tp)
	for tc in aux.Next(g) do
		local e2=Effect.CreateEffect(c)
		e2:SetType(EFFECT_TYPE_SINGLE)
		e2:SetCode(EFFECT_INDESTRUCTABLE_BATTLE)
		e2:SetLabel(turn,ac,afid,dfid)
		e2:SetValue(s.indes)
		e2:SetReset(RESET_EVENT+RESETS_STANDARD+RESET_PHASE+PHASE_DAMAGE)
		tc:RegisterEffect(e2)
	end
end
--whether the battle now is the one the turn, the attack count and the field ids name
function s.isbattle(turn,ac,afid,dfid)
	local a=Duel.GetAttacker()
	local d=Duel.GetAttackTarget()
	if Duel.GetTurnCount()~=turn or not a or a:GetAttackAnnouncedCount()~=ac or a:GetRealFieldID()~=afid then return false end
	if dfid==0 then return not d end
	return d~=nil and d:GetRealFieldID()==dfid
end
--the monsters still in that battle; none in another
function s.battlers(turn,ac,afid,dfid)
	local g=Group.CreateGroup()
	if not s.isbattle(turn,ac,afid,dfid) then return g end
	local a=Duel.GetAttacker()
	local d=Duel.GetAttackTarget()
	if a:IsRelateToBattle() then g:AddCard(a) end
	if d and d:IsRelateToBattle() then g:AddCard(d) end
	return g
end
function s.indes(e,c)
	return s.isbattle(e:GetLabel()) and e:GetHandler():IsRelateToBattle()
end
function s.rmcon(e,tp,eg,ep,ev,re,r,rp)
	local fid,turn,ac,afid,dfid=e:GetLabel()
	if not s.isbattle(turn,ac,afid,dfid) then return false end
	local a=Duel.GetAttacker()
	local d=Duel.GetAttackTarget()
	return a:IsRelateToBattle() or (d~=nil and d:IsRelateToBattle())
end
function s.rmop(e,tp,eg,ep,ev,re,r,rp)
	local fid,turn,ac,afid,dfid=e:GetLabel()
	local g=s.battlers(turn,ac,afid,dfid)
	if Duel.Remove(g,0,REASON_EFFECT+REASON_TEMPORARY)==0 then return end
	local og=Duel.GetOperatedGroup():Filter(Card.IsLocation,nil,LOCATION_REMOVED)
	for rc in aux.Next(og) do
		rc:RegisterFlagEffect(id,RESET_EVENT+RESETS_STANDARD+RESET_PHASE+PHASE_END,EFFECT_FLAG_CLIENT_HINT,5,fid,aux.Stringid(id,4))
		local rep=rc:GetPreviousControler()
		local e1=Effect.CreateEffect(e:GetHandler())
		e1:SetDescription(aux.Stringid(id,3))
		e1:SetType(EFFECT_TYPE_FIELD+EFFECT_TYPE_CONTINUOUS)
		e1:SetCode(EVENT_PHASE+PHASE_STANDBY)
		e1:SetLabelObject(rc)
		e1:SetCountLimit(1)
		e1:SetCondition(s.retcon)
		e1:SetOperation(s.retop)
		if Duel.GetTurnPlayer()==rep then
			e1:SetReset(RESET_PHASE+PHASE_STANDBY+RESET_SELF_TURN,3)
			e1:SetLabel(Duel.GetTurnCount()+4,fid)
		else
			e1:SetReset(RESET_PHASE+PHASE_STANDBY+RESET_SELF_TURN,2)
			e1:SetLabel(Duel.GetTurnCount()+3,fid)
		end
		Duel.RegisterEffect(e1,rep)
	end
end
function s.retcon(e,tp,eg,ep,ev,re,r,rp)
	local dt,fid=e:GetLabel()
	if Duel.GetTurnPlayer()~=tp or Duel.GetTurnCount()~=dt then return false end
	return e:GetLabelObject():GetFlagEffectLabel(id)==fid
end
function s.retop(e,tp,eg,ep,ev,re,r,rp)
	local tc=e:GetLabelObject()
	Duel.ReturnToField(tc)
	tc:ResetFlagEffect(id)
end
function s.cfilter(c,rc,fid)
	local code1,code2=rc:GetOriginalCodeRule()
	return c:IsFaceup() and c:IsOriginalCodeRule(code1,code2)
		and c:GetFlagEffectLabel(id)==fid
end
function s.discon(e,tp,eg,ep,ev,re,r,rp)
	local rc=re:GetHandler()
	return rc and re:IsActiveType(TYPE_MONSTER)
		and Duel.IsExistingMatchingCard(s.cfilter,tp,LOCATION_REMOVED,LOCATION_REMOVED,1,nil,rc,e:GetHandler():GetFieldID())
end
function s.disop(e,tp,eg,ep,ev,re,r,rp)
	Duel.NegateEffect(ev)
end
function s.thcon(e,tp,eg,ep,ev,re,r,rp)
	return tp==Duel.GetTurnPlayer()
end
function s.thcost(e,tp,eg,ep,ev,re,r,rp,chk)
	if chk==0 then return aux.IsPlayerCanNormalDraw(tp) end
	aux.GiveUpNormalDraw(e,tp,EFFECT_FLAG_OATH)
end
function s.thfilter(c)
	return c:IsType(TYPE_MONSTER) and c:IsAbleToHand()
end
function s.thtg(e,tp,eg,ep,ev,re,r,rp,chk)
	if chk==0 then return Duel.IsExistingMatchingCard(s.thfilter,tp,LOCATION_DECK,0,1,nil) end
	Duel.SetOperationInfo(0,CATEGORY_TOHAND,nil,1,tp,LOCATION_DECK)
end
function s.thop(e,tp,eg,ep,ev,re,r,rp)
	Duel.Hint(HINT_SELECTMSG,tp,HINTMSG_ATOHAND)
	local g=Duel.SelectMatchingCard(tp,s.thfilter,tp,LOCATION_DECK,0,1,1,nil)
	if g:GetCount()>0 then
		Duel.SendtoHand(g,nil,REASON_EFFECT)
		Duel.ConfirmCards(1-tp,g)
	end
end
