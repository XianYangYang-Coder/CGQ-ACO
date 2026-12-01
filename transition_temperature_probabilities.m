function [probabilities,temperature,normalizedEntropy] = ...
    transition_temperature_probabilities(baseWeights,stagnationCount, ...
    iterationCount,gain,skipParameterValidation)
%TRANSITION_TEMPERATURE_PROBABILITIES Flatten ACO choices after stagnation.
%   The temperature grows linearly with stagnation until a short window is
%   filled. Raising valid nonnegative weights to 1/temperature preserves
%   their ordering while flattening their normalized probabilities.

if nargin<5,skipParameterValidation=false;end
if ~skipParameterValidation
    validateattributes(baseWeights,{'numeric'}, ...
        {'real','vector','nonempty'},mfilename,'baseWeights');
    validateattributes(stagnationCount,{'numeric'}, ...
        {'real','finite','scalar','integer','>=',0},mfilename,'stagnationCount');
    validateattributes(iterationCount,{'numeric'}, ...
        {'real','finite','scalar','integer','positive'},mfilename,'iterationCount');
    validateattributes(gain,{'numeric'}, ...
        {'real','finite','scalar','>=',0},mfilename,'gain');
end

baseWeights=double(baseWeights);
stagnationWindow=max(3,round(0.1*iterationCount));
stagnationRatio=min(stagnationCount/stagnationWindow,1);
temperature=1+gain*stagnationRatio;

weightSum=sum(baseWeights);
validWeights=all(isfinite(baseWeights))&&all(baseWeights>=0) && ...
    isfinite(weightSum)&&weightSum>0;
if ~validWeights
    probabilities=ones(size(baseWeights))/numel(baseWeights);
elseif gain==0||temperature==1
    % Keep the original normalization branch bit-for-bit when disabled.
    probabilities=baseWeights/weightSum;
else
    temperedWeights=baseWeights.^(1/temperature);
    temperedSum=sum(temperedWeights);
    if any(~isfinite(temperedWeights))||~isfinite(temperedSum)||temperedSum<=0
        probabilities=ones(size(baseWeights))/numel(baseWeights);
    else
        probabilities=temperedWeights/temperedSum;
    end
end

if isscalar(probabilities)
    normalizedEntropy=0;
else
    positive=probabilities>0;
    normalizedEntropy=-sum(probabilities(positive).* ...
        log(probabilities(positive)))/log(numel(probabilities));
    normalizedEntropy=min(max(normalizedEntropy,0),1);
end
end
