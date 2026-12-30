--光の封札剣
function c49587034.initial_effect(c)
	--Activate
	local e1=Effect.CreateEffect(c)
	e1:SetCategory(CATEGORY_REMOVE)
	e1:SetType(EFFECT_TYPE_ACTIVATE)
	e1:SetCode(EVENT_FREE_CHAIN)
	e1:SetHintTiming(0,TIMING_END_PHASE)
	e1:SetTarget(c49587034.target)
	e1:SetOperation(c49587034.activate)
	c:RegisterEffect(e1)
end
function c49587034.advance(e)
	-- 同一张陷阱再次发动时，推进最近一次仍有效的计时。
	local flags={e:GetHandler():IsHasEffect(EFFECT_FLAG_EFFECT+1082946)}
	for i=#flags,1,-1 do
		local op=flags[i]:GetOperation()
		if type(op)=="function" then return op() end
	end
end
function c49587034.target(e,tp,eg,ep,ev,re,r,rp,chk)
	if chk==0 then return Duel.IsExistingMatchingCard(Card.IsAbleToRemove,tp,0,LOCATION_HAND,1,nil,tp,POS_FACEDOWN) end
	Duel.SetOperationInfo(0,CATEGORY_REMOVE,nil,1,1-tp,LOCATION_HAND)
end
function c49587034.activate(e,tp,eg,ep,ev,re,r,rp)
	local g=Duel.GetFieldGroup(1-tp,LOCATION_HAND,0)
	local rs=g:RandomSelect(1-tp,1)
	local card=rs:GetFirst()
	if card==nil then return end
	if Duel.Remove(card,POS_FACEDOWN,REASON_EFFECT)>0 and card:IsLocation(LOCATION_REMOVED) and e:IsHasType(EFFECT_TYPE_ACTIVATE) then
		local c=e:GetHandler()
		-- 火钟从实际发动的陷阱读取操作，复制效果时也要登记。
		if not c[c] then
			local counter=Effect.CreateEffect(c)
			counter:SetType(EFFECT_TYPE_SINGLE)
			counter:SetCode(49587034)
			counter:SetOperation(c49587034.advance)
			c:RegisterEffect(counter,true)
			getmetatable(c)[c]=counter
		end
		local p=1-tp
		local last=Duel.GetTurnCount(p)
		-- 对方回合发动时，当回合计为第 1 回合。
		if Duel.GetTurnPlayer()==p then last=last-1 end
		local due=last+4
		local reset=RESET_PHASE+PHASE_STANDBY+RESET_OPPO_TURN
		local function remaining()
			local pending=Duel.GetTurnPlayer()==p and Duel.GetCurrentPhase()<=PHASE_STANDBY
			return due-Duel.GetTurnCount(p)+(pending and 1 or 0)
		end
		local n=remaining()
		local clock=c:RegisterFlagEffect(1082946,reset,0,n)
		local e1=Effect.CreateEffect(c)
		local e2=Effect.CreateEffect(c)
		local function finish()
			clock:Reset()
			e1:Reset()
			e2:Reset()
		end
		e1:SetType(EFFECT_TYPE_FIELD+EFFECT_TYPE_CONTINUOUS)
		e1:SetCode(EVENT_PHASE+PHASE_STANDBY)
		e1:SetReset(reset,n)
		e1:SetCondition(function()
			local turn=Duel.GetTurnCount(p)
			return Duel.GetTurnPlayer()==p and (turn>last or turn==due)
		end)
		e1:SetOperation(function()
			last=Duel.GetTurnCount(p)
			c:SetTurnCounter(4+last-due)
			if last==due then
				finish()
				Duel.SendtoHand(card,nil,REASON_EFFECT)
			end
		end)
		Duel.RegisterEffect(e1,tp)
		e2:SetType(EFFECT_TYPE_FIELD+EFFECT_TYPE_CONTINUOUS)
		e2:SetCode(EVENT_MOVE)
		e2:SetReset(reset,n)
		e2:SetCondition(function(_,_,eg) return eg:IsContains(card) end)
		e2:SetOperation(finish)
		Duel.RegisterEffect(e2,tp)
		-- 火钟只推进期限，回手由准备阶段处理。
		clock:SetOperation(function()
			due=due-1
			local left=remaining()
			if left<=0 then return finish() end
			clock:SetReset(reset,left)
			e1:SetReset(reset,left)
			e2:SetReset(reset,left)
			c:SetTurnCounter(4-math.min(left,due-last))
		end)
	end
end
