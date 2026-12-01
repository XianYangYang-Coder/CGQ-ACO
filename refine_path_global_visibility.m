function result=refine_path_global_visibility(pathRC,gridMap,opts)
%REFINE_PATH_GLOBAL_VISIBILITY Non-degrading global visibility refinement.
%   RESULT=REFINE_PATH_GLOBAL_VISIBILITY(PATHRC,GRIDMAP,OPTS) constructs
%   every collision-free forward connection between nodes of PATHRC and
%   solves the resulting visibility DAG globally.  Continuous path length
%   is the primary objective, turn count is secondary, and total turn angle
%   is tertiary.  The refined path is constrained to use no more turns than
%   the input path, so the input remains a feasible non-degrading fallback.
%
%   GRIDMAP uses 1 for obstacles and 0 for free cells.  PATHRC is an N-by-2
%   matrix of integer [row column] cell centres.  Direct connections between
%   non-adjacent nodes are allowed when the traversed cells are free.
%
%   Options:
%     enabled             - false returns the input path exactly (true)
%     allowCornerCutting  - diagonal corner contact follows the retained
%                           Q-ACO model when true (true)
%     angleTolerance      - turn detection tolerance in radians (1e-10)
%     lengthTolerance     - relative floating-point tie tolerance (1e-12)
%     maxStateCount       - memory guard for edge/turn DP states (2e7)

if nargin<3 || isempty(opts),opts=struct;end
opts=applyDefaults(opts);
validateInputs(pathRC,gridMap,opts);

timer=tic;
gridMap=logical(gridMap);
pathRC=double(pathRC);
[rawLength,rawTurns,rawAngle]=pathMetrics(pathRC,opts.angleTolerance);

if ~opts.enabled
    result=packResult(pathRC,pathRC,pathRC,rawLength,rawTurns,rawAngle, ...
        rawLength,rawTurns,rawAngle,rawLength,rawTurns,rawAngle,0, ...
        toc(timer),false,0,0,0,'disabled',opts);
    return;
end

assert(pathIsSafe(pathRC,gridMap,opts.allowCornerCutting), ...
    'Input path contains an obstacle-crossing segment.');

if size(pathRC,1)<=2
    result=packResult(pathRC,pathRC,pathRC,rawLength,rawTurns,rawAngle, ...
        rawLength,rawTurns,rawAngle,rawLength,rawTurns,rawAngle,0, ...
        toc(timer),false,0,0,0,'path_has_at_most_two_nodes',opts);
    return;
end

graphTimer=tic;
[visible,edgeLength,visibleEdgeCount]=buildVisibilityGraph( ...
    pathRC,gridMap,opts.allowCornerCutting);
visibilityGraphSeconds=toc(graphTimer);
nodeCount=size(pathRC,1);
for node=1:nodeCount-1
    assert(visible(node,node+1), ...
        'Every adjacent input-path pair must remain visible.');
end

greedyTimer=tic;
greedyPath=greedyVisibilityPath(pathRC,visible);
[greedyLength,greedyTurns,greedyAngle]=pathMetrics( ...
    greedyPath,opts.angleTolerance);
greedySeconds=toc(greedyTimer);

dpTimer=tic;
[candidatePath,dpReason]=solveVisibilityDAG(pathRC,visible,edgeLength, ...
    rawTurns,opts);
[candidateLength,candidateTurns,candidateAngle]=pathMetrics( ...
    candidatePath,opts.angleTolerance);
dynamicProgrammingSeconds=toc(dpTimer);

lengthLimit=rawLength+relativeTolerance(rawLength,opts.lengthTolerance);
safeCandidate=pathIsSafe(candidatePath,gridMap,opts.allowCornerCutting);
nonDegrading=candidateLength<=lengthLimit && candidateTurns<=rawTurns;
guardFallback=~safeCandidate || ~nonDegrading;
solverFallback=~strcmp(dpReason,'global_dp_solution');
fallbackUsed=guardFallback || solverFallback;
if guardFallback
    refinedPath=pathRC;
    refinedLength=rawLength;
    refinedTurns=rawTurns;
    refinedAngle=rawAngle;
    if ~safeCandidate
        reason='candidate_failed_collision_check';
    else
        reason='candidate_failed_non_degradation_guard';
    end
elseif solverFallback
    refinedPath=pathRC;
    refinedLength=rawLength;
    refinedTurns=rawTurns;
    refinedAngle=rawAngle;
    reason=dpReason;
else
    refinedPath=candidatePath;
    refinedLength=candidateLength;
    refinedTurns=candidateTurns;
    refinedAngle=candidateAngle;
    reason=dpReason;
end

result=packResult(pathRC,greedyPath,refinedPath,rawLength,rawTurns, ...
    rawAngle,greedyLength,greedyTurns,greedyAngle,refinedLength, ...
    refinedTurns,refinedAngle,visibleEdgeCount,toc(timer),fallbackUsed, ...
    visibilityGraphSeconds,greedySeconds,dynamicProgrammingSeconds, ...
    reason,opts);
end

function opts=applyDefaults(opts)
defaults=struct('enabled',true,'allowCornerCutting',true, ...
    'angleTolerance',1e-10,'lengthTolerance',1e-12, ...
    'maxStateCount',2e7);
names=fieldnames(defaults);
for index=1:numel(names)
    name=names{index};
    if ~isfield(opts,name)||isempty(opts.(name)),opts.(name)=defaults.(name);end
end
end

function validateInputs(pathRC,gridMap,opts)
validateattributes(pathRC,{'numeric'}, ...
    {'2d','ncols',2,'nonempty','finite','real'});
assert(size(pathRC,1)>=2,'pathRC must contain at least two nodes.');
assert(all(pathRC(:)==round(pathRC(:))), ...
    'pathRC coordinates must be integer grid-cell centres.');
validateattributes(gridMap,{'numeric','logical'},{'2d','nonempty'});
validateattributes(opts.enabled,{'logical','numeric'},{'scalar'});
validateattributes(opts.allowCornerCutting,{'logical','numeric'},{'scalar'});
validateattributes(opts.angleTolerance,{'numeric'}, ...
    {'scalar','real','finite','nonnegative'});
validateattributes(opts.lengthTolerance,{'numeric'}, ...
    {'scalar','real','finite','nonnegative'});
validateattributes(opts.maxStateCount,{'numeric'}, ...
    {'scalar','real','finite','positive'});
rows=size(gridMap,1);columns=size(gridMap,2);
assert(all(pathRC(:,1)>=1&pathRC(:,1)<=rows& ...
    pathRC(:,2)>=1&pathRC(:,2)<=columns), ...
    'pathRC contains a node outside gridMap.');
indices=sub2ind(size(gridMap),pathRC(:,1),pathRC(:,2));
assert(~any(logical(gridMap(indices))), ...
    'pathRC contains an obstacle node.');
assert(~any(all(diff(pathRC,1,1)==0,2)), ...
    'pathRC contains consecutive duplicate nodes.');
end

function [visible,edgeLength,edgeCount]=buildVisibilityGraph( ...
        pathRC,gridMap,allowCornerCutting)
nodeCount=size(pathRC,1);
visible=false(nodeCount,nodeCount);
edgeLength=inf(nodeCount,nodeCount);
edgeCount=0;
for from=1:nodeCount-1
    for to=from+1:nodeCount
        if segmentIsSafe(pathRC(from,:),pathRC(to,:),gridMap, ...
                allowCornerCutting)
            visible(from,to)=true;
            edgeLength(from,to)=hypot( ...
                pathRC(to,1)-pathRC(from,1), ...
                pathRC(to,2)-pathRC(from,2));
            edgeCount=edgeCount+1;
        end
    end
end
end

function path=greedyVisibilityPath(pathRC,visible)
nodeCount=size(pathRC,1);
indices=1;
anchor=1;
while anchor<nodeCount
    next=find(visible(anchor,:),1,'last');
    assert(~isempty(next)&&next>anchor, ...
        'Visibility graph lost an adjacent input edge.');
    indices(end+1)=next; %#ok<AGROW>
    anchor=next;
end
path=pathRC(indices,:);
end

function [path,reason]=solveVisibilityDAG(pathRC,visible,edgeLength, ...
        maximumTurns,opts)
nodeCount=size(pathRC,1);
[edgeFrom,edgeTo]=find(visible);
edgeLinear=sub2ind(size(visible),edgeFrom,edgeTo);
lengths=edgeLength(edgeLinear);
edgeCount=numel(edgeFrom);
edgeIdentifier=zeros(nodeCount,nodeCount,'uint32');
for edge=1:edgeCount
    edgeIdentifier(edgeFrom(edge),edgeTo(edge))=uint32(edge);
end

stateCount=edgeCount*(maximumTurns+1);
if stateCount>opts.maxStateCount
    path=pathRC;
    reason='state_limit_fallback';
    return;
end

bestLength=inf(edgeCount,maximumTurns+1);
bestAngle=inf(edgeCount,maximumTurns+1);
bestNodeCount=inf(edgeCount,maximumTurns+1);
parentEdge=zeros(edgeCount,maximumTurns+1,'uint32');
parentTurns=zeros(edgeCount,maximumTurns+1,'uint32');

startEdges=find(edgeFrom==1);
for listIndex=1:numel(startEdges)
    edge=startEdges(listIndex);
    bestLength(edge,1)=lengths(edge);
    bestAngle(edge,1)=0;
    bestNodeCount(edge,1)=2;
end

for middle=2:nodeCount-1
    incoming=find(edgeTo==middle);
    outgoing=find(edgeFrom==middle);
    for incomingIndex=1:numel(incoming)
        previousEdge=incoming(incomingIndex);
        previousNode=edgeFrom(previousEdge);
        finiteTurns=find(isfinite(bestLength(previousEdge,:)))-1;
        if isempty(finiteTurns),continue;end
        for outgoingIndex=1:numel(outgoing)
            nextEdge=outgoing(outgoingIndex);
            nextNode=edgeTo(nextEdge);
            angle=turnAngle(pathRC(previousNode,:),pathRC(middle,:), ...
                pathRC(nextNode,:));
            turnIncrement=double(angle>opts.angleTolerance);
            for turnIndex=1:numel(finiteTurns)
                oldTurns=finiteTurns(turnIndex);
                newTurns=oldTurns+turnIncrement;
                if newTurns>maximumTurns,continue;end
                oldColumn=oldTurns+1;
                newColumn=newTurns+1;
                candidateLength=bestLength(previousEdge,oldColumn)+ ...
                    lengths(nextEdge);
                candidateAngle=bestAngle(previousEdge,oldColumn)+angle;
                candidateNodes=bestNodeCount(previousEdge,oldColumn)+1;
                if betterWithinState(candidateLength,candidateAngle, ...
                        candidateNodes,bestLength(nextEdge,newColumn), ...
                        bestAngle(nextEdge,newColumn), ...
                        bestNodeCount(nextEdge,newColumn),opts)
                    bestLength(nextEdge,newColumn)=candidateLength;
                    bestAngle(nextEdge,newColumn)=candidateAngle;
                    bestNodeCount(nextEdge,newColumn)=candidateNodes;
                    parentEdge(nextEdge,newColumn)=uint32(previousEdge);
                    parentTurns(nextEdge,newColumn)=uint32(oldTurns);
                end
            end
        end
    end
end

finishEdges=find(edgeTo==nodeCount);
bestEdge=0;bestTurns=0;finalLength=inf;finalAngle=inf;finalNodes=inf;
for finishIndex=1:numel(finishEdges)
    edge=finishEdges(finishIndex);
    for turns=0:maximumTurns
        column=turns+1;
        candidateLength=bestLength(edge,column);
        if ~isfinite(candidateLength),continue;end
        candidateAngle=bestAngle(edge,column);
        candidateNodes=bestNodeCount(edge,column);
        if betterFinal(candidateLength,turns,candidateAngle,candidateNodes, ...
                finalLength,bestTurns,finalAngle,finalNodes,opts)
            bestEdge=edge;bestTurns=turns;finalLength=candidateLength;
            finalAngle=candidateAngle;finalNodes=candidateNodes;
        end
    end
end

if bestEdge==0
    path=pathRC;
    reason='no_dp_solution_fallback';
    return;
end

reverseIndices=edgeTo(bestEdge);
edge=bestEdge;
turns=bestTurns;
while edge~=0
    from=edgeFrom(edge);
    reverseIndices(end+1)=from; %#ok<AGROW>
    parent=double(parentEdge(edge,turns+1));
    previousTurns=double(parentTurns(edge,turns+1));
    edge=parent;
    turns=previousTurns;
end
indices=fliplr(reverseIndices);
assert(indices(1)==1&&indices(end)==nodeCount&& ...
    all(diff(indices)>0),'DP reconstruction produced invalid node order.');
path=pathRC(indices,:);
reason='global_dp_solution';

% Retain the lookup to make accidental duplicate edge creation visible in
% tests and static review without changing the DP representation.
assert(nnz(edgeIdentifier)==edgeCount,'Duplicate visibility edge detected.');
end

function yes=betterWithinState(candidateLength,candidateAngle, ...
        candidateNodes,currentLength,currentAngle,currentNodes,opts)
if ~isfinite(currentLength),yes=true;return;end
tolerance=relativeTolerance(max(abs([candidateLength currentLength])), ...
    opts.lengthTolerance);
if candidateLength<currentLength-tolerance,yes=true;return;end
if abs(candidateLength-currentLength)>tolerance,yes=false;return;end
if candidateAngle<currentAngle-opts.angleTolerance,yes=true;return;end
if abs(candidateAngle-currentAngle)>opts.angleTolerance,yes=false;return;end
yes=candidateNodes<currentNodes;
end

function yes=betterFinal(candidateLength,candidateTurns,candidateAngle, ...
        candidateNodes,currentLength,currentTurns,currentAngle,currentNodes,opts)
if ~isfinite(currentLength),yes=true;return;end
tolerance=relativeTolerance(max(abs([candidateLength currentLength])), ...
    opts.lengthTolerance);
if candidateLength<currentLength-tolerance,yes=true;return;end
if abs(candidateLength-currentLength)>tolerance,yes=false;return;end
if candidateTurns<currentTurns,yes=true;return;end
if candidateTurns>currentTurns,yes=false;return;end
if candidateAngle<currentAngle-opts.angleTolerance,yes=true;return;end
if abs(candidateAngle-currentAngle)>opts.angleTolerance,yes=false;return;end
yes=candidateNodes<currentNodes;
end

function yes=pathIsSafe(pathRC,gridMap,allowCornerCutting)
yes=true;
for index=1:size(pathRC,1)-1
    if ~segmentIsSafe(pathRC(index,:),pathRC(index+1,:),gridMap, ...
            allowCornerCutting)
        yes=false;
        return;
    end
end
end

function yes=segmentIsSafe(startRC,endRC,gridMap,allowCornerCutting)
current=startRC;
target=endRC;
rowDelta=target(1)-current(1);
columnDelta=target(2)-current(2);
rowStep=sign(rowDelta);
columnStep=sign(columnDelta);
if rowDelta==0
    rowIncrement=inf;nextRowBoundary=inf;
else
    rowIncrement=1/abs(rowDelta);
    nextRowBoundary=0.5/abs(rowDelta);
end
if columnDelta==0
    columnIncrement=inf;nextColumnBoundary=inf;
else
    columnIncrement=1/abs(columnDelta);
    nextColumnBoundary=0.5/abs(columnDelta);
end

yes=cellIsFree(current,gridMap);
while yes && ~isequal(current,target)
    simultaneous=isfinite(nextRowBoundary)&&isfinite(nextColumnBoundary) && ...
        abs(nextRowBoundary-nextColumnBoundary)<= ...
        64*eps(max([1 nextRowBoundary nextColumnBoundary]));
    old=current;
    if simultaneous
        current=current+[rowStep columnStep];
        nextRowBoundary=nextRowBoundary+rowIncrement;
        nextColumnBoundary=nextColumnBoundary+columnIncrement;
        if ~allowCornerCutting
            sideRow=old+[rowStep 0];
            sideColumn=old+[0 columnStep];
            if ~cellIsFree(sideRow,gridMap)|| ...
                    ~cellIsFree(sideColumn,gridMap)
                yes=false;
                return;
            end
        end
    elseif nextRowBoundary<nextColumnBoundary
        current=current+[rowStep 0];
        nextRowBoundary=nextRowBoundary+rowIncrement;
    else
        current=current+[0 columnStep];
        nextColumnBoundary=nextColumnBoundary+columnIncrement;
    end
    yes=cellIsFree(current,gridMap);
end
end

function yes=cellIsFree(rc,gridMap)
yes=rc(1)>=1&&rc(1)<=size(gridMap,1)&&rc(2)>=1&& ...
    rc(2)<=size(gridMap,2)&&~gridMap(rc(1),rc(2));
end

function [lengthValue,turnCount,totalAngle]=pathMetrics(pathRC,angleTolerance)
delta=diff(pathRC,1,1);
lengthValue=sum(hypot(delta(:,1),delta(:,2)));
turnCount=0;
totalAngle=0;
for index=2:size(pathRC,1)-1
    angle=turnAngle(pathRC(index-1,:),pathRC(index,:),pathRC(index+1,:));
    if angle>angleTolerance,turnCount=turnCount+1;end
    totalAngle=totalAngle+angle;
end
end

function angle=turnAngle(first,middle,last)
incoming=middle-first;
outgoing=last-middle;
crossMagnitude=abs(incoming(1)*outgoing(2)-incoming(2)*outgoing(1));
angle=atan2(crossMagnitude,dot(incoming,outgoing));
end

function tolerance=relativeTolerance(scale,factor)
tolerance=factor*max(1,scale);
end

function result=packResult(rawPath,greedyPath,refinedPath,rawLength, ...
        rawTurns,rawAngle,greedyLength,greedyTurns,greedyAngle, ...
        refinedLength,refinedTurns,refinedAngle,edgeCount,elapsed, ...
        fallbackUsed,visibilityGraphSeconds,greedySeconds, ...
        dynamicProgrammingSeconds,reason,opts)
result=struct( ...
    'algorithm','Non-degrading global visibility dynamic pruning', ...
    'pathRC',refinedPath, ...
    'rawPathRC',rawPath, ...
    'greedyPathRC',greedyPath, ...
    'length',refinedLength, ...
    'turnCount',refinedTurns, ...
    'totalTurnAngle',refinedAngle, ...
    'nodeCount',size(refinedPath,1), ...
    'rawLength',rawLength, ...
    'rawTurnCount',rawTurns, ...
    'rawTotalTurnAngle',rawAngle, ...
    'rawNodeCount',size(rawPath,1), ...
    'greedyLength',greedyLength, ...
    'greedyTurnCount',greedyTurns, ...
    'greedyTotalTurnAngle',greedyAngle, ...
    'greedyNodeCount',size(greedyPath,1), ...
    'lengthImprovementPct',relativeImprovement(rawLength,refinedLength), ...
    'turnImprovementPct',relativeImprovement(rawTurns,refinedTurns), ...
    'visibleEdgeCount',edgeCount, ...
    'elapsedSeconds',elapsed, ...
    'visibilityGraphSeconds',visibilityGraphSeconds, ...
    'greedySeconds',greedySeconds, ...
    'dynamicProgrammingSeconds',dynamicProgrammingSeconds, ...
    'fallbackUsed',fallbackUsed, ...
    'reason',reason, ...
    'options',opts);
end

function value=relativeImprovement(reference,candidate)
if reference==0
    value=double(candidate==0)*0;
    if candidate~=0,value=NaN;end
else
    value=100*(reference-candidate)/reference;
end
end
