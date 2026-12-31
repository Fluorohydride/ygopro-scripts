--翻弄するエルフの剣士
function c52077741.initial_effect(c)
	--indes
	local e1=Effect.CreateEffect(c)
	e1:SetType(EFFECT_TYPE_SINGLE)
	e1:SetCode(EFFECT_INDESTRUCTABLE_BATTLE)
	e1:SetValue(c52077741.indes)
	c:RegisterEffect(e1)
end
function c52077741.indes(e,c)
	local de=c:IsHasEffect(EFFECT_DEFENSE_ATTACK)
	if c:IsDefensePos() and Duel.GetAttacker()==c and de and de:GetValue()==1 then
		return c:IsDefenseAbove(1900)
	else
		return c:IsAttackAbove(1900)
	end
end
