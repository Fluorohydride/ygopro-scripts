--ジャンク・コレクター
function c58242947.initial_effect(c)
	--copy trap
	local e1=Effect.CreateEffect(c)
	e1:SetDescription(aux.Stringid(58242947,0))
	e1:SetType(EFFECT_TYPE_QUICK_O)
	e1:SetRange(LOCATION_MZONE)
	e1:SetCode(EVENT_FREE_CHAIN)
	e1:SetHintTiming(0,0x1e1)
	e1:SetCost(c58242947.cost)
	e1:SetTarget(c58242947.target)
	e1:SetOperation(c58242947.operation)
	c:RegisterEffect(e1)
end
function c58242947.filter(c,exc)
	if c:GetType()~=TYPE_TRAP or not c:IsAbleToRemoveAsCost() then return false end
	local te=c:CheckActivateEffect(false,true,false)
	if not te then return false end
	if not te:IsHasProperty(EFFECT_FLAG_CARD_TARGET) then return true end
	-- Keep the original activation conditions, then recheck targets without
	-- the cost monster. Field searches skip cards in STATUS_SPSUMMON_STEP.
	local prev=exc:IsStatus(STATUS_SPSUMMON_STEP)
	exc:SetStatus(STATUS_SPSUMMON_STEP,true)
	local ok,checked=pcall(Card.CheckActivateEffect,c,true,true,false)
	exc:SetStatus(STATUS_SPSUMMON_STEP,prev)
	if not ok then error(checked) end
	return checked==te
end
function c58242947.cost(e,tp,eg,ep,ev,re,r,rp,chk)
	local c=e:GetHandler()
	if chk==0 then return c:IsAbleToRemoveAsCost()
		and Duel.IsExistingMatchingCard(c58242947.filter,tp,LOCATION_GRAVE,0,1,nil,c) end
	Duel.Hint(HINT_SELECTMSG,tp,aux.Stringid(58242947,1))
	local g=Duel.SelectMatchingCard(tp,c58242947.filter,tp,LOCATION_GRAVE,0,1,1,nil,c)
	local te=g:GetFirst():CheckActivateEffect(false,true,true)
	c58242947[Duel.GetCurrentChain()]=te
	g:AddCard(c)
	Duel.Remove(g,POS_FACEUP,REASON_COST)
end
---dynamic target
function c58242947.target(e,tp,eg,ep,ev,re,r,rp,chk,chkc)
	local te=c58242947[Duel.GetCurrentChain()]
	if chkc then
		local tg=te:GetTarget()
		return tg(e,tp,eg,ep,ev,re,r,rp,0,true)
	end
	if chk==0 then return true end
	if not te then return end
	e:SetProperty(te:GetProperty())
	local tg=te:GetTarget()
	if tg then tg(e,tp,eg,ep,ev,re,r,rp,1) end
	Duel.ClearOperationInfo(0)
end
function c58242947.operation(e,tp,eg,ep,ev,re,r,rp)
	local te=c58242947[Duel.GetCurrentChain()]
	if not te then return end
	local op=te:GetOperation()
	if op then op(e,tp,eg,ep,ev,re,r,rp) end
end
