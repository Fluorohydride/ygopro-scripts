--ペアサイクロイド
function c16114248.initial_effect(c)
	c:EnableReviveLimit()
	aux.AddFusionProc(c,{insf=true},
		{match=c16114248.ffilter,min=2,goal=c16114248.matgoal,goal_classifier=aux.FusionCodeKey})
	--direct attack
	local e1=Effect.CreateEffect(c)
	e1:SetType(EFFECT_TYPE_SINGLE)
	e1:SetCode(EFFECT_DIRECT_ATTACK)
	c:RegisterEffect(e1)
end
function c16114248.ffilter(c)
	return c:IsRace(RACE_MACHINE)
end
function c16114248.matgoal(g)
	return not aux.DifferentFusionCodes(g,g:GetFirst())
end
