function [gatedScore,effectiveConfidence] = apply_q_confidence_gate( ...
    localScore,stateConfidence,confidenceGate)
%APPLY_Q_CONFIDENCE_GATE Gate Q-based evaporation guidance by confidence.
% confidenceGate=0 exactly recovers the previous linear confidence blend.

validateattributes(localScore,{'numeric'}, ...
    {'real','finite','nonempty','>=',0,'<=',1},mfilename,'localScore');
validateattributes(stateConfidence,{'numeric'}, ...
    {'real','finite','scalar','>=',0,'<=',1},mfilename,'stateConfidence');
validateattributes(confidenceGate,{'numeric'}, ...
    {'real','finite','scalar','>=',0,'<',1},mfilename,'confidenceGate');

if stateConfidence<=confidenceGate
    effectiveConfidence=0;
else
    effectiveConfidence=(stateConfidence-confidenceGate)/(1-confidenceGate);
end
gatedScore=0.5+effectiveConfidence.*(localScore-0.5);
gatedScore=min(max(gatedScore,0),1);
end
