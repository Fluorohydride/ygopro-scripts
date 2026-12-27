--マジックカード「エネミーコントローラー」
local s,id,o=GetID()
function s.initial_effect(c)
	aux.AddCodeList(c,id)
	--Activate
	local e1=Effect.CreateEffect(c)
	e1:SetDescription(aux.Stringid(id,0))
	e1:SetCategory(CATEGORY_SUMMON+CATEGORY_MSET)
	e1:SetType(EFFECT_TYPE_ACTIVATE)
	e1:SetProperty(EFFECT_FLAG_CARD_TARGET)
	e1:SetCode(EVENT_FREE_CHAIN)
	e1:SetHintTiming(0,TIMINGS_CHECK_MONSTER+TIMING_END_PHASE)
	e1:SetCountLimit(1,id)
	e1:SetCost(s.cost)
	e1:SetTarget(s.target)
	e1:SetOperation(s.activate)
	c:RegisterEffect(e1)
	--to hand
	local e2=Effect.CreateEffect(c)
	e2:SetDescription(aux.Stringid(id,1))
	e2:SetCategory(CATEGORY_TOHAND+CATEGORY_SEARCH)
	e2:SetType(EFFECT_TYPE_IGNITION)
	e2:SetRange(LOCATION_GRAVE)
	e2:SetCountLimit(1,id)
	e2:SetCost(aux.bfgcost)
	e2:SetTarget(s.thtg)
	e2:SetOperation(s.thop)
	c:RegisterEffect(e2)
end
function s.cost(e,tp,eg,ep,ev,re,r,rp,chk)
	if chk==0 then return Duel.CheckLPCost(tp,1000) end
	Duel.PayLPCost(tp,1000)
end
function s.filter(c)
	return c:IsFaceup()
end
function s.target(e,tp,eg,ep,ev,re,r,rp,chk,chkc)
	if chkc then return chkc:IsLocation(LOCATION_MZONE) and chkc:IsControler(1-tp) and s.filter(chkc) end
	if chk==0 then return Duel.IsExistingTarget(s.filter,tp,0,LOCATION_MZONE,1,nil) end
	Duel.Hint(HINT_SELECTMSG,tp,HINTMSG_TARGET)
	local g=Duel.SelectTarget(tp,s.filter,tp,0,LOCATION_MZONE,1,1,nil)
	Duel.SetOperationInfo(0,CATEGORY_DESTROY,g,1,0,0)
end
function s.regeffect(c,ec)
	local e=Effect.CreateEffect(ec)
	e:SetType(EFFECT_TYPE_SINGLE)
	e:SetCode(EFFECT_EXTRA_RELEASE)
	e:SetReset(RESET_EVENT+RESETS_STANDARD)
	c:RegisterEffect(e,true)
	return e
end
--the target is released instead of 1 of your own monsters: what sc releases by a way of its own (your hand, the opponent's field) does not count,
--what another card lets you release instead of your own does
function s.permitted(sc,c)
	if c:IsHasEffect(EFFECT_EXTRA_RELEASE) or c:IsHasEffect(EFFECT_EXTRA_RELEASE_SUM) then return true end
	for _,te in ipairs({sc:IsHasEffect(EFFECT_ADD_EXTRA_TRIBUTE)}) do
		local tg=te:GetTarget()
		if not te:IsHasProperty(EFFECT_FLAG_INITIAL) and (not tg or tg(te,c)) then return true end
	end
	return false
end
function s.limitval(e,c)
	local sc=e:GetHandler()
	return not (c:IsOnField() and c:IsControler(sc:GetControler())) and not s.permitted(sc,c)
end
function s.limiteffect(sc,ec)
	local e=Effect.CreateEffect(ec)
	e:SetType(EFFECT_TYPE_SINGLE)
	e:SetCode(EFFECT_TRIBUTE_LIMIT)
	e:SetValue(s.limitval)
	e:SetReset(RESET_EVENT+RESETS_STANDARD)
	sc:RegisterEffect(e,true)
	return e
end
--how many must be released: the target, and that of another card
function s.mustcount(tp)
	return Duel.GetMatchingGroupCount(Card.IsHasEffect,tp,0,LOCATION_MZONE,nil,EFFECT_EXTRA_RELEASE)
end
function s.sumfilter(c,e,tp)
	local le=s.limiteffect(c,e:GetHandler())
	local ct=s.mustcount(tp)
	local res=c:IsSummonable(true,nil,ct) or c:IsMSetable(true,nil,ct)
	le:Reset()
	return res
end
function s.activate(e,tp,eg,ep,ev,re,r,rp)
	local tc=Duel.GetFirstTarget()
	if tc:IsRelateToChain() and tc:IsType(TYPE_MONSTER) then
		local b1=true
		local tse=s.regeffect(tc,e:GetHandler())
		local b2=tc:IsControler(1-tp) and Duel.IsExistingMatchingCard(s.sumfilter,tp,LOCATION_HAND,0,1,nil,e,tp)
		tse:Reset()
		local op=aux.SelectFromOptions(tp,
			{b1,aux.Stringid(id,2),1},
			{b2,aux.Stringid(id,3),2})
		if op==1 then
			Duel.Destroy(tc,REASON_EFFECT)
		else
			Duel.Hint(HINT_SELECTMSG,tp,HINTMSG_SUMMON)
			tse=s.regeffect(tc,e:GetHandler())
			local g=Duel.SelectMatchingCard(tp,s.sumfilter,tp,LOCATION_HAND,0,1,1,nil,e,tp)
			tse:Reset()
			local sc=g:GetFirst()
			if sc then
				local se=s.regeffect(tc,e:GetHandler())
				local le=s.limiteffect(sc,e:GetHandler())
				local ct=s.mustcount(tp)
				local restored=false
				local cleanups={}
				local function restore()
					if restored then return end
					restored=true
					se:Reset()
					le:Reset()
					for _,ce in ipairs(cleanups) do
						ce:Reset()
					end
				end
				local function reg_restore(event,con)
					local rse=Effect.CreateEffect(e:GetHandler())
					rse:SetType(EFFECT_TYPE_FIELD+EFFECT_TYPE_CONTINUOUS)
					rse:SetCode(event)
					if con then
						rse:SetCondition(con)
					end
					rse:SetOperation(restore)
					Duel.RegisterEffect(rse,tp)
					table.insert(cleanups,rse)
				end
				reg_restore(EVENT_RELEASE,function(e2,tp,eg,ep,ev,re,r,rp)
					return r&REASON_SUMMON~=0
				end)
				local s1=sc:IsSummonable(true,nil,ct)
				local s2=sc:IsMSetable(true,nil,ct)
				if (s1 and s2 and Duel.SelectPosition(tp,sc,POS_FACEUP_ATTACK+POS_FACEDOWN_DEFENSE)==POS_FACEUP_ATTACK) or not s2 then
					Duel.Summon(tp,sc,true,nil,ct)
				elseif s2 then
					Duel.MSet(tp,sc,true,nil,ct)
				else
					restore()
				end
			end
		end
	end
end
function s.thfilter(c)
	return c:IsCode(id) and c:IsAbleToHand()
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
