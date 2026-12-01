function results = run_qaco_vs_original_multimap(profile,mapCount,masterSeed,qInitMode,mapSource,confidenceCap,mapIndices,qEvaporationSpread,qConfidenceGate,transitionTemperatureGain,indexedRandomMode,transitionHeadroomExponent,secondaryOptimizationMode)
% NOTE: The retained default Q-ACO uses Q initialization, Q-selective
% evaporation, and octile improvement-headroom transition weighting with
% gamma=1.25.  Pass transitionHeadroomExponent=0 for the pre-headroom arm.
%RUN_QACO_VS_ORIGINAL_MULTIMAP 多随机地图上的纯 Q-ACO 对比实验。
%
% 这是一个可以直接运行的单文件，比较：
%   1) Traditional ACO：用户最初代码中的均匀初始信息素 ACO；
%   2) Q-ACO：先训练 Q-learning，再把 Q 值转换为初始信息素。
%
% 不包含 A*、ALNS、UCB、负信息素或其他融合模块。
%
% 使用方法：
%   R = run_qaco_vs_original_multimap();
%   R = run_qaco_vs_original_multimap('quick',8,20260805);
%   R = run_qaco_vs_original_multimap('paper',12,20260805);
%   R = run_qaco_vs_original_multimap('quick',8,20260805,'confidence');
%   R = run_qaco_vs_original_multimap('quick',4,20260805, ...
%       'confidence','screenshot_test');
%   R = run_qaco_vs_original_multimap('quick',4,20260805, ...
%       'confidence','screenshot_test',0.75,[],0.15,0,0.20,false,0);
%   R = run_qaco_vs_original_multimap('complex100',4,20260824, ...
%       'confidence','headroom_confirmation',0.75,5:8,0.15,0,0,true, ...
%       1.25,'record_only');
%
% 参数含义：
%   profile    'smoke' | 'quick' | 'paper'
%   mapCount   自动生成的随机连通地图数量，可以改成 4、8、12、20...
%   masterSeed 地图主随机种子；修改它可生成另一批环境。
%
% 主要统计量：
%   ShortestLength          多次重复中出现的最短路径长度
%   MeanLength              多次重复的平均最终路径长度
%   MeanConvergenceIteration 最终最好路径首次出现代数的平均值
%   SuccessRate             找到可行路径的比例
%
% "平均收敛次数"在本程序中定义为：每次独立运行中，最终最好路径第一次
% 出现的迭代代数，然后对所有成功运行求平均。

if nargin<1 || isempty(profile),profile='quick';end
if nargin<2 || isempty(mapCount),mapCount=8;end
if nargin<3 || isempty(masterSeed),masterSeed=20260805;end
if nargin<4 || isempty(qInitMode),qInitMode='confidence';end
if nargin<5 || isempty(mapSource),mapSource='random';end
if nargin<6 || isempty(confidenceCap),confidenceCap=0.75;end
if nargin<7, mapIndices=[];end
if nargin<8 || isempty(qEvaporationSpread),qEvaporationSpread=0.15;end
if nargin<9 || isempty(qConfidenceGate),qConfidenceGate=0;end
if nargin<10 || isempty(transitionTemperatureGain),transitionTemperatureGain=0;end
if nargin<11 || isempty(indexedRandomMode),indexedRandomMode=false;end
if nargin<12 || isempty(transitionHeadroomExponent),transitionHeadroomExponent=1.25;end
if nargin<13 || isempty(secondaryOptimizationMode),secondaryOptimizationMode='off';end
profile=lower(char(profile));
qInitMode=lower(char(qInitMode));
mapSource=lower(char(mapSource));
secondaryOptimizationMode=lower(char(secondaryOptimizationMode));
assert(ismember(profile,{'smoke','screen','quick','paper','tune','confirm', ...
    'full_tune','generalize','complex100'}), ...
    'profile 必须是 smoke、quick、paper 或 tune。');
assert(isscalar(mapCount)&&mapCount>=1&&mapCount==round(mapCount), ...
    'mapCount 必须是正整数。');
assert(ismember(qInitMode,{'fixed','confidence'}), ...
    'qInitMode 必须是 fixed 或 confidence。');
assert(ismember(mapSource,{'random','screenshot_test', ...
    'headroom_confirmation'}), ...
    'mapSource 必须是 random 或 screenshot_test。');
assert(isscalar(confidenceCap)&&isfinite(confidenceCap) && ...
    confidenceCap>0&&confidenceCap<=1, ...
    'confidenceCap 必须在 (0,1] 内。');

assert(isscalar(qEvaporationSpread)&&isfinite(qEvaporationSpread) && ...
    qEvaporationSpread>=0&&qEvaporationSpread<=0.30, ...
    'qEvaporationSpread must be in [0,0.30].');
assert(isscalar(qConfidenceGate)&&isfinite(qConfidenceGate) && ...
    qConfidenceGate>=0&&qConfidenceGate<1, ...
    'qConfidenceGate must be in [0,1).');
assert(isscalar(transitionTemperatureGain) && ...
    isfinite(transitionTemperatureGain) && ...
    transitionTemperatureGain>=0&&transitionTemperatureGain<=2, ...
    'transitionTemperatureGain must be in [0,2].');
assert(isscalar(indexedRandomMode) && ...
    (islogical(indexedRandomMode)||ismember(indexedRandomMode,[0 1])), ...
    'indexedRandomMode must be a logical scalar.');
indexedRandomMode=logical(indexedRandomMode);
assert(isscalar(transitionHeadroomExponent) && ...
    isfinite(transitionHeadroomExponent) && transitionHeadroomExponent>=0 && ...
    transitionHeadroomExponent<=2, ...
    'transitionHeadroomExponent must be in [0,2].');
assert(ismember(secondaryOptimizationMode,{'off','record_only'}), ...
    'secondaryOptimizationMode must be ''off'' or ''record_only''.');

close all;
cfg=configuration(profile,masterSeed);
cfg.qInitMode=qInitMode;
cfg.mapSource=mapSource;
cfg.confidenceCap=confidenceCap;
cfg.qEvaporationSpread=qEvaporationSpread;
cfg.qConfidenceGate=qConfidenceGate;
cfg.transitionTemperatureGain=transitionTemperatureGain;
cfg.indexedRandomMode=indexedRandomMode;
cfg.transitionHeadroomExponent=transitionHeadroomExponent;
cfg.secondaryOptimizationMode=secondaryOptimizationMode;
cfg.qAlgorithmName=sprintf( ...
    ['Q-selective evaporation + stagnation temperature + octile ' ...
    'headroom (d=%.2f, gate=%.2f, k=%.2f, head=%.2f)'], ...
    qEvaporationSpread,qConfidenceGate,transitionTemperatureGain, ...
    transitionHeadroomExponent);
if strcmp(qInitMode,'confidence')
    cfg.outputBase=sprintf( ...
        'QACO_%s_qevap%03d_gate%03d_temp%03d_head%03d_%s_cap%03d_vs_original', ...
        qInitMode,round(100*qEvaporationSpread),round(100*qConfidenceGate), ...
        round(100*transitionTemperatureGain), ...
        round(100*transitionHeadroomExponent),mapSource, ...
        round(100*confidenceCap));
else
    cfg.outputBase=sprintf( ...
        'QACO_%s_qevap%03d_gate%03d_temp%03d_head%03d_%s_vs_original', ...
        qInitMode,round(100*qEvaporationSpread),round(100*qConfidenceGate), ...
        round(100*transitionTemperatureGain), ...
        round(100*transitionHeadroomExponent),mapSource);
end
if indexedRandomMode,cfg.outputBase=[cfg.outputBase '_indexed'];end
if strcmp(secondaryOptimizationMode,'record_only')
    cfg.outputBase=[cfg.outputBase '_tciter_recordonly'];
    cfg.qAlgorithmName=[cfg.qAlgorithmName ' + per-iteration TC-LVDP (record only)'];
end
% Keep new ant-budget runs separate from historical result files.
cfg.outputBase=sprintf('%s_ants%d',cfg.outputBase,cfg.antCount);
if strcmp(mapSource,'screenshot_test')
    sourceFile='qlearning_ACO_multimap_results.mat';
    assert(isfile(sourceFile),'找不到截图对应的地图文件：%s',sourceFile);
    loaded=load(sourceFile,'maps');
    maps=loaded.maps(5:8);
    seedMapIndices=1:numel(maps);
    if ~isempty(mapIndices)
        assert(all(mapIndices>=1)&&all(mapIndices<=numel(maps)) && ...
            all(mapIndices==round(mapIndices)), ...
            'mapIndices 必须是截图测试地图中的有效编号 1 到 4。');
        maps=maps(mapIndices);
        seedMapIndices=mapIndices;
    end
elseif strcmp(mapSource,'headroom_confirmation')
    sourceFile=fullfile(fileparts(mfilename('fullpath')), ...
        'QACO_headroom_confirmation_maps.mat');
    assert(isfile(sourceFile), ...
        'Missing preregistered headroom-confirmation maps: %s',sourceFile);
    expectedHash='DDDD07DFC19526450F055A63EDA9E75CBCAB2A09EF6F2B629D4492E9AC6FE2C4';
    assert(strcmp(file_sha256(sourceFile),expectedHash), ...
        'The frozen headroom-confirmation map file failed its SHA-256 check.');
    loaded=load(sourceFile,'maps','seed','capacityAudit');
    assert(isfield(loaded,'maps')&&numel(loaded.maps)==8&& ...
        isfield(loaded,'seed'), ...
        'The headroom-confirmation file must contain exactly eight maps.');
    assert(masterSeed==loaded.seed, ...
        ['The preregistered map suite uses master seed %d; received %d. ' ...
        'Use the frozen seed so maps and paired random streams remain auditable.'], ...
        loaded.seed,masterSeed);
    assert(isfield(loaded,'capacityAudit')&& ...
        isfield(loaded.capacityAudit,'candidateResultsIncluded')&& ...
        ~logical(loaded.capacityAudit.candidateResultsIncluded), ...
        'Frozen maps must certify that candidate results were not used for selection.');
    maps=loaded.maps;
    seedMapIndices=1:numel(maps);
    if ~isempty(mapIndices)
        assert(all(mapIndices>=1)&&all(mapIndices<=numel(maps)) && ...
            all(mapIndices==round(mapIndices)), ...
            'mapIndices must contain integers from 1 to 8.');
        maps=maps(mapIndices);
        seedMapIndices=mapIndices;
    end
    assert(mapCount==numel(maps), ...
        'mapCount must match the number of selected frozen maps (%d).',numel(maps));
else
    maps=generateMapSuite(mapCount,cfg);
    seedMapIndices=1:numel(maps);
end
nMap=numel(maps);
details=repmat(struct,nMap,1);

% 汇总表预分配
Map=cell(nMap,1);MapSize=cell(nMap,1);ObstacleDensity=zeros(nMap,1);
Repeats=repmat(cfg.repeats,nMap,1);
TraditionalShortestLength=nan(nMap,1);QACOShortestLength=nan(nMap,1);
TraditionalMeanLength=nan(nMap,1);QACOMeanLength=nan(nMap,1);
TraditionalStdLength=nan(nMap,1);QACOStdLength=nan(nMap,1);
TraditionalMeanConvergenceIteration=nan(nMap,1);
QACOMeanConvergenceIteration=nan(nMap,1);
TraditionalSuccessRate=zeros(nMap,1);QACOSuccessRate=zeros(nMap,1);
TraditionalMeanTurnCount=nan(nMap,1);QACOMeanTurnCount=nan(nMap,1);
ShortestImprovementPct=nan(nMap,1);MeanLengthImprovementPct=nan(nMap,1);
ConvergenceImprovementPct=nan(nMap,1);TurnCountImprovementPct=nan(nMap,1);
TraditionalMeanTime=nan(nMap,1);QACOMeanTime=nan(nMap,1);

% 每次重复的原始记录
runRows=struct([]);runRow=0;

fprintf('\n====================================================================\n');
fprintf(' Original ACO vs Q-ACO (%s initialization) | %s | maps=%d | repeats=%d\n', ...
    cfg.qInitMode,profile,nMap,cfg.repeats);
fprintf(' ACO parameters: iterations=%d, ants=%d, alpha=%.1f, beta=%.1f\n', ...
    cfg.iterations,cfg.antCount,cfg.alpha,cfg.beta);
fprintf(' Q-ACO update: Q-selective evaporation spread = %.2f (fades to zero)\n', ...
    cfg.qEvaporationSpread);
fprintf(' Q-confidence gate = %.2f\n',cfg.qConfidenceGate);
fprintf(' Stagnation transition-temperature gain = %.2f\n', ...
    cfg.transitionTemperatureGain);
fprintf(' Octile transition-headroom exponent = %.2f\n', ...
    cfg.transitionHeadroomExponent);
fprintf(' Indexed common random numbers = %d\n',cfg.indexedRandomMode);
fprintf(' Per-iteration secondary optimization = %s\n', ...
    cfg.secondaryOptimizationMode);
fprintf('====================================================================\n');

for mapIndex=1:nMap
    item=maps(mapIndex);
    fprintf('\n[%d/%d] %s | actual obstacles %.1f%%\n', ...
        mapIndex,nMap,item.Name,100*item.Density);
    D=gridAdjacency(item.Grid,cfg.noCornerCutting);
    S=rcToNode(item.Start,size(item.Grid,2));
    E=rcToNode(item.Goal,size(item.Grid,2));
    assert(~isempty(breadthFirstPath(D,S,E)),'生成地图不连通。');

    baseLength=nan(cfg.repeats,1);qLength=nan(cfg.repeats,1);
    baseIteration=nan(cfg.repeats,1);qIteration=nan(cfg.repeats,1);
    baseTime=nan(cfg.repeats,1);qTime=nan(cfg.repeats,1);
    qTrainingTime=nan(cfg.repeats,1);qSearchTime=nan(cfg.repeats,1);
    qPipelineTime=nan(cfg.repeats,1);qTCRefinementTime=zeros(cfg.repeats,1);
    baseConvergence=nan(cfg.iterations,cfg.repeats);
    qConvergence=nan(cfg.iterations,cfg.repeats);
    baseTemperatureHistory=nan(cfg.iterations,cfg.repeats);
    baseStagnationHistory=nan(cfg.iterations,cfg.repeats);
    baseEntropyHistory=nan(cfg.iterations,cfg.repeats);
    baseHeadroomActivationHistory=nan(cfg.iterations,cfg.repeats);
    baseHeadroomRetainedRatioHistory=nan(cfg.iterations,cfg.repeats);
    qTemperatureHistory=nan(cfg.iterations,cfg.repeats);
    qStagnationHistory=nan(cfg.iterations,cfg.repeats);
    qEntropyHistory=nan(cfg.iterations,cfg.repeats);
    qHeadroomActivationHistory=nan(cfg.iterations,cfg.repeats);
    qHeadroomRetainedRatioHistory=nan(cfg.iterations,cfg.repeats);
    qRhoMeanHistory=nan(cfg.iterations,cfg.repeats);
    qRhoMinHistory=nan(cfg.iterations,cfg.repeats);
    qRhoMaxHistory=nan(cfg.iterations,cfg.repeats);
    qTCBestSoFar=nan(cfg.iterations,cfg.repeats);
    qTCCandidateLength=nan(cfg.iterations,cfg.repeats);
    qTCBestTurnHistory=nan(cfg.iterations,cfg.repeats);
    qTCExecutionTime=zeros(cfg.iterations,cfg.repeats);
    qTCExecuted=false(cfg.iterations,cfg.repeats);
    qTCBestPaths=cell(cfg.repeats,1);
    qTCRunRecords=cell(cfg.repeats,1);
    qTCBestLengths=nan(cfg.repeats,1);
    qTCBestIterations=nan(cfg.repeats,1);
    qTCBestTurns=nan(cfg.repeats,1);
    baseBestPaths=cell(cfg.repeats,1);qBestPaths=cell(cfg.repeats,1);
    baseTurnCounts=nan(cfg.repeats,1);qTurnCounts=nan(cfg.repeats,1);
    baseBest=inf;qBest=inf;baseBestPath=[];qBestPath=[];
    baseBestTurns=inf;qBestTurns=inf;

    for repeat=1:cfg.repeats
        % 成对随机种子：两个 ACO 使用相同随机序列，唯一差异是初始信息素。
        sourceMapIndex=seedMapIndices(mapIndex);
        acoSeed=masterSeed+200000+1000*sourceMapIndex+repeat;
        qSeed=masterSeed+100000+1000*sourceMapIndex+repeat;

        baseCfg=cfg;
        baseCfg.transitionTemperatureGain=0;
        baseCfg.transitionHeadroomExponent=0;
        baseCfg.secondaryOptimizationMode='off';
        timer=tic;
        base=runACO(D,S,E,item.Goal,size(item.Grid,2),item.Grid, ...
            baseCfg,[],[],acoSeed);
        baseTime(repeat)=toc(timer);

        timer=tic;
        [QTable,trainingReturn]=trainQ(D,S,E,size(item.Grid),cfg,qSeed);
        qTrainingTime(repeat)=toc(timer);
        [qInitial,qEvaporationGuide]=qToPheromone(QTable,D,cfg.tauMin,cfg.tauMax, ...
            cfg.tauContrast,cfg.qInitMode,cfg.confidenceCap,cfg.qConfidenceGate);
        timer=tic;
        qResult=runACO(D,S,E,item.Goal,size(item.Grid,2),item.Grid,cfg, ...
            qInitial,qEvaporationGuide,acoSeed);
        qPipelineTime(repeat)=toc(timer);
        qTCRefinementTime(repeat)=qResult.tcLvdp.totalSeconds;
        qSearchTime(repeat)=max(qPipelineTime(repeat)- ...
            qTCRefinementTime(repeat),0);
        qTime(repeat)=qTrainingTime(repeat)+qPipelineTime(repeat);

        if base.success
            baseLength(repeat)=base.bestLength;
            baseIteration(repeat)=base.bestIteration;
            baseBestPaths{repeat}=base.bestPath;
            baseTurnCounts(repeat)=base.turnCount;
            if base.bestLength<baseBest-1e-12 || ...
                    (abs(base.bestLength-baseBest)<=1e-12 && ...
                    base.turnCount<baseBestTurns)
                baseBest=base.bestLength;baseBestPath=base.bestPath;
                baseBestTurns=base.turnCount;
            end
        end
        if qResult.success
            qLength(repeat)=qResult.bestLength;
            qIteration(repeat)=qResult.bestIteration;
            qBestPaths{repeat}=qResult.bestPath;
            qTurnCounts(repeat)=qResult.turnCount;
            if qResult.bestLength<qBest-1e-12 || ...
                    (abs(qResult.bestLength-qBest)<=1e-12 && ...
                    qResult.turnCount<qBestTurns)
                qBest=qResult.bestLength;qBestPath=qResult.bestPath;
                qBestTurns=qResult.turnCount;
            end
        end
        baseConvergence(:,repeat)=base.bestSoFar;
        qConvergence(:,repeat)=qResult.bestSoFar;
        baseTemperatureHistory(:,repeat)=base.temperatureHistory;
        baseStagnationHistory(:,repeat)=base.stagnationHistory;
        baseEntropyHistory(:,repeat)=base.transitionEntropyHistory;
        baseHeadroomActivationHistory(:,repeat)=base.headroomActivationHistory;
        baseHeadroomRetainedRatioHistory(:,repeat)= ...
            base.headroomRetainedCandidateRatioHistory;
        qTemperatureHistory(:,repeat)=qResult.temperatureHistory;
        qStagnationHistory(:,repeat)=qResult.stagnationHistory;
        qEntropyHistory(:,repeat)=qResult.transitionEntropyHistory;
        qHeadroomActivationHistory(:,repeat)=qResult.headroomActivationHistory;
        qHeadroomRetainedRatioHistory(:,repeat)= ...
            qResult.headroomRetainedCandidateRatioHistory;
        qRhoMeanHistory(:,repeat)=qResult.rhoHistory;
        qRhoMinHistory(:,repeat)=qResult.rhoMinHistory;
        qRhoMaxHistory(:,repeat)=qResult.rhoMaxHistory;
        qTCBestSoFar(:,repeat)=qResult.tcLvdp.bestSoFar;
        qTCCandidateLength(:,repeat)=qResult.tcLvdp.candidateLengthHistory;
        qTCBestTurnHistory(:,repeat)=qResult.tcLvdp.bestTurnHistory;
        qTCExecutionTime(:,repeat)=qResult.tcLvdp.elapsedSecondsHistory;
        qTCExecuted(:,repeat)=qResult.tcLvdp.executedHistory;
        qTCBestPaths{repeat}=qResult.tcLvdp.bestPath;
        qTCRunRecords{repeat}=qResult.tcLvdp;
        qTCBestLengths(repeat)=qResult.tcLvdp.bestLength;
        qTCBestIterations(repeat)=qResult.tcLvdp.bestIteration;
        qTCBestTurns(repeat)=qResult.tcLvdp.turnCount;

        runRow=runRow+1;
        runRows(runRow).MapIndex=mapIndex;
        runRows(runRow).Map=string(item.Name);
        runRows(runRow).Repeat=repeat;
        runRows(runRow).ACOSeed=acoSeed;
        runRows(runRow).QSeed=qSeed;
        runRows(runRow).TraditionalLength=baseLength(repeat);
        runRows(runRow).QACOLength=qLength(repeat);
        runRows(runRow).TraditionalConvergenceIteration=baseIteration(repeat);
        runRows(runRow).QACOConvergenceIteration=qIteration(repeat);
        runRows(runRow).TraditionalTime=baseTime(repeat);
        runRows(runRow).QACOTime=qTime(repeat);
        runRows(runRow).QTrainingTime=qTrainingTime(repeat);
        runRows(runRow).QACOSearchTime=qSearchTime(repeat);
        runRows(runRow).QACOPipelineTime=qPipelineTime(repeat);
        runRows(runRow).QACOTCLVDPTime=qTCRefinementTime(repeat);
        runRows(runRow).QACOTCLVDPFinalLength=qTCBestLengths(repeat);
        runRows(runRow).QACOTCLVDPFinalTurnCount=qTCBestTurns(repeat);
        runRows(runRow).TraditionalTurnCount=baseTurnCounts(repeat);
        runRows(runRow).QACOTurnCount=qTurnCounts(repeat);
        runRows(runRow).QACOHeadroomMeanActivationRate=mean( ...
            qResult.headroomActivationHistory,'omitnan');
        runRows(runRow).QACOHeadroomMeanRetainedCandidateRatio=mean( ...
            qResult.headroomRetainedCandidateRatioHistory,'omitnan');
        runRows(runRow).IndexedRandomMode=cfg.indexedRandomMode;

        fprintf('  run %2d/%d | original=%s @%s | Q-ACO=%s @%s\n', ...
            repeat,cfg.repeats,numberOrFail(baseLength(repeat)), ...
            integerOrFail(baseIteration(repeat)),numberOrFail(qLength(repeat)), ...
            integerOrFail(qIteration(repeat)));
    end

    Map{mapIndex}=item.Name;
    MapSize{mapIndex}=sprintf('%dx%d',size(item.Grid,1),size(item.Grid,2));
    ObstacleDensity(mapIndex)=item.Density;
    TraditionalShortestLength(mapIndex)=min(baseLength,[],'omitnan');
    QACOShortestLength(mapIndex)=min(qLength,[],'omitnan');
    TraditionalMeanLength(mapIndex)=mean(baseLength,'omitnan');
    QACOMeanLength(mapIndex)=mean(qLength,'omitnan');
    TraditionalStdLength(mapIndex)=std(baseLength,'omitnan');
    QACOStdLength(mapIndex)=std(qLength,'omitnan');
    TraditionalMeanConvergenceIteration(mapIndex)=mean(baseIteration,'omitnan');
    QACOMeanConvergenceIteration(mapIndex)=mean(qIteration,'omitnan');
    TraditionalSuccessRate(mapIndex)=mean(isfinite(baseLength));
    QACOSuccessRate(mapIndex)=mean(isfinite(qLength));
    TraditionalMeanTurnCount(mapIndex)=mean(baseTurnCounts,'omitnan');
    QACOMeanTurnCount(mapIndex)=mean(qTurnCounts,'omitnan');
    TraditionalMeanTime(mapIndex)=mean(baseTime,'omitnan');
    QACOMeanTime(mapIndex)=mean(qTime,'omitnan');
    ShortestImprovementPct(mapIndex)=percentDecrease( ...
        TraditionalShortestLength(mapIndex),QACOShortestLength(mapIndex));
    MeanLengthImprovementPct(mapIndex)=percentDecrease( ...
        TraditionalMeanLength(mapIndex),QACOMeanLength(mapIndex));
    ConvergenceImprovementPct(mapIndex)=percentDecrease( ...
        TraditionalMeanConvergenceIteration(mapIndex), ...
        QACOMeanConvergenceIteration(mapIndex));
    TurnCountImprovementPct(mapIndex)=percentDecrease( ...
        TraditionalMeanTurnCount(mapIndex),QACOMeanTurnCount(mapIndex));

    details(mapIndex).Map=item;
    details(mapIndex).Traditional=struct('lengths',baseLength, ...
        'bestIterations',baseIteration,'times',baseTime, ...
        'allConvergence',baseConvergence, ...
        'allTransitionTemperature',baseTemperatureHistory, ...
        'allStagnationCount',baseStagnationHistory, ...
        'allTransitionEntropy',baseEntropyHistory, ...
        'allHeadroomActivationRate',baseHeadroomActivationHistory, ...
        'allHeadroomRetainedCandidateRatio', ...
        baseHeadroomRetainedRatioHistory, ...
        'bestPaths',{baseBestPaths},'turnCounts',baseTurnCounts, ...
        'meanConvergence',mean(baseConvergence,2,'omitnan'), ...
        'shortestPath',baseBestPath,'shortestLength',baseBest);
    details(mapIndex).QACO=struct('lengths',qLength, ...
        'bestIterations',qIteration,'times',qTime, ...
        'trainingTimes',qTrainingTime,'searchTimes',qSearchTime, ...
        'allConvergence',qConvergence, ...
        'allTransitionTemperature',qTemperatureHistory, ...
        'allStagnationCount',qStagnationHistory, ...
        'allTransitionEntropy',qEntropyHistory, ...
        'allHeadroomActivationRate',qHeadroomActivationHistory, ...
        'allHeadroomRetainedCandidateRatio',qHeadroomRetainedRatioHistory, ...
        'bestPaths',{qBestPaths},'turnCounts',qTurnCounts, ...
        'meanConvergence',mean(qConvergence,2,'omitnan'), ...
        'shortestPath',qBestPath,'shortestLength',qBest, ...
        'lastQTable',QTable,'lastTrainingReturn',trainingReturn, ...
        'allRhoHistory',qRhoMeanHistory, ...
        'allRhoMinHistory',qRhoMinHistory, ...
        'allRhoMaxHistory',qRhoMaxHistory, ...
        'lastTemperatureHistory',qResult.temperatureHistory, ...
        'lastStagnationHistory',qResult.stagnationHistory, ...
        'lastTransitionEntropyHistory',qResult.transitionEntropyHistory, ...
        'lastHeadroomActivationHistory',qResult.headroomActivationHistory, ...
        'lastHeadroomRetainedCandidateRatioHistory', ...
        qResult.headroomRetainedCandidateRatioHistory, ...
        'lastRhoHistory',qResult.rhoHistory, ...
        'lastRhoMinHistory',qResult.rhoMinHistory, ...
        'lastRhoMaxHistory',qResult.rhoMaxHistory, ...
        'TCLVDP',struct('mode',cfg.secondaryOptimizationMode, ...
        'allBestSoFar',qTCBestSoFar, ...
        'allCandidateLength',qTCCandidateLength, ...
        'allBestTurnHistory',qTCBestTurnHistory, ...
        'allElapsedSeconds',qTCExecutionTime, ...
        'allExecuted',qTCExecuted, ...
        'bestPaths',{qTCBestPaths}, ...
        'bestLengths',qTCBestLengths, ...
        'bestIterations',qTCBestIterations, ...
        'turnCounts',qTCBestTurns, ...
        'totalSeconds',qTCRefinementTime, ...
        'pipelineTimes',qPipelineTime, ...
        'acoOnlyTimes',qSearchTime, ...
        'runs',{qTCRunRecords}));
end

summary=table(Map,MapSize,ObstacleDensity,Repeats, ...
    TraditionalShortestLength,QACOShortestLength, ...
    TraditionalMeanLength,QACOMeanLength, ...
    TraditionalStdLength,QACOStdLength, ...
    TraditionalMeanConvergenceIteration,QACOMeanConvergenceIteration, ...
    TraditionalSuccessRate,QACOSuccessRate, ...
    TraditionalMeanTurnCount,QACOMeanTurnCount, ...
    ShortestImprovementPct,MeanLengthImprovementPct,ConvergenceImprovementPct, ...
    TurnCountImprovementPct,TraditionalMeanTime,QACOMeanTime);
runDetails=struct2table(runRows);

fprintf('\n========================= MAP SUMMARY =========================\n');
disp(summary(:,{'Map','TraditionalShortestLength','QACOShortestLength', ...
    'TraditionalMeanConvergenceIteration','QACOMeanConvergenceIteration', ...
    'TraditionalMeanTurnCount','QACOMeanTurnCount', ...
    'MeanLengthImprovementPct','TurnCountImprovementPct'}));
fprintf('Across-map mean final-length improvement: %.2f%%\n', ...
    mean(MeanLengthImprovementPct,'omitnan'));
fprintf('Across-map mean convergence-iteration improvement: %.2f%%\n', ...
    mean(ConvergenceImprovementPct,'omitnan'));
fprintf('Across-map mean turn-count improvement: %.2f%%\n', ...
    mean(TurnCountImprovementPct,'omitnan'));

writetable(summary,[cfg.outputBase '_map_summary.csv']);
writetable(runDetails,[cfg.outputBase '_run_details.csv']);
save([cfg.outputBase '_multimap_results.mat'], ...
    'summary','runDetails','details','maps','cfg');
plotMapPages(details,cfg);
plotSummary(summary,cfg);

results=struct('summary',summary,'runDetails',runDetails, ...
    'details',details,'maps',maps,'configuration',cfg);
fprintf('\nSaved:\n');
fprintf('  %s_map_summary.csv\n',cfg.outputBase);
fprintf('  %s_run_details.csv\n',cfg.outputBase);
fprintf('  %s_multimap_results.mat\n',cfg.outputBase);
fprintf('  %s_maps_*.png\n',cfg.outputBase);
fprintf('  %s_summary.png\n\n',cfg.outputBase);
end

%% 参数配置
function cfg=configuration(profile,masterSeed)
cfg.profile=profile;
cfg.masterSeed=masterSeed;
cfg.alpha=1;
cfg.beta=7;
cfg.rho=0.30;
cfg.depositStrength=1;
cfg.uniformTau=8;

% 与最初代码一致：允许八邻域对角移动，包括障碍角点之间的对角穿越。
% 如果机器人不能切墙角，可改成 true，但两种算法必须同时修改。
cfg.noCornerCutting=false;

cfg.qLearningRate=0.18;
cfg.qDiscount=0.95;
cfg.qEpsilonStart=1.00;
cfg.qEpsilonEnd=0.05;
cfg.goalReward=100;
cfg.progressReward=4;
cfg.tauMin=1;
cfg.tauMax=12;
cfg.tauContrast=1.5;

% 地图尺寸和障碍率会循环使用；mapCount 可以大于这里的行数。
cfg.mapSizes=[20 20;20 20;25 25;25 25;30 30;30 30;35 35;40 40];
cfg.mapDensities=[0.15;0.25;0.18;0.28;0.20;0.27;0.23;0.26];
cfg.mapsPerFigure=4;

switch profile
    case 'smoke'
        cfg.repeats=2;cfg.iterations=25;cfg.antCount=15;cfg.qEpisodes=250;
    case 'screen'
        cfg.repeats=3;cfg.iterations=60;cfg.antCount=50;cfg.qEpisodes=800;
    case 'quick'
        cfg.repeats=5;cfg.iterations=60;cfg.antCount=50;cfg.qEpisodes=800;
    case 'tune'
        cfg.repeats=6;cfg.iterations=30;cfg.antCount=50;cfg.qEpisodes=300;
    case 'confirm'
        cfg.repeats=10;cfg.iterations=60;cfg.antCount=50;cfg.qEpisodes=800;
    case 'complex100'
        cfg.repeats=10;cfg.iterations=100;cfg.antCount=50;cfg.qEpisodes=800;
    case 'full_tune'
        cfg.repeats=12;cfg.iterations=60;cfg.antCount=50;cfg.qEpisodes=800;
    case 'generalize'
        cfg.repeats=5;cfg.iterations=60;cfg.antCount=50;cfg.qEpisodes=800;
    case 'paper'
        cfg.repeats=30;cfg.iterations=100;cfg.antCount=50;cfg.qEpisodes=1500;
end
end

%% 原始 ACO / Q-ACO 共用主体
function result=runACO(D,S,E,goalRC,nCols,gridMap,cfg,initialTau,evaporationGuide,seed)
N=size(D,1);
if isempty(initialTau)
    Tau=cfg.uniformTau*ones(N,N);
else
    Tau=initialTau;
end

Eta=zeros(1,N);
for node=1:N
    [r,c]=nodeToRC(node,nCols);
    if node==E,Eta(node)=100;else,Eta(node)=1/hypot(r-goalRC(1),c-goalRC(2));end
end
if cfg.transitionHeadroomExponent>0
    octileDistance=octileGoalDistance(N,nCols,goalRC);
    edgeLowerBound=D+octileDistance;
else
    edgeLowerBound=[];
end

rng(seed,'twister');
if cfg.indexedRandomMode
    indexedUniforms=rand(cfg.iterations,cfg.antCount,N);
else
    indexedUniforms=[];
end
bestLength=inf;bestPath=[];bestIteration=NaN;bestTurnCount=inf;
iterationBest=nan(cfg.iterations,1);bestSoFar=nan(cfg.iterations,1);
rhoHistory=nan(cfg.iterations,1);
rhoMinHistory=nan(cfg.iterations,1);
rhoMaxHistory=nan(cfg.iterations,1);
temperatureHistory=nan(cfg.iterations,1);
stagnationHistory=nan(cfg.iterations,1);
transitionEntropyHistory=nan(cfg.iterations,1);
headroomActivationHistory=zeros(cfg.iterations,1);
headroomRetainedCandidateRatioHistory=ones(cfg.iterations,1);
tcEnabled=strcmp(cfg.secondaryOptimizationMode,'record_only');
tcCandidateLengthHistory=nan(cfg.iterations,1);
tcBestSoFar=nan(cfg.iterations,1);
tcCandidateTurnHistory=nan(cfg.iterations,1);
tcBestTurnHistory=nan(cfg.iterations,1);
tcElapsedSecondsHistory=zeros(cfg.iterations,1);
tcExecutedHistory=false(cfg.iterations,1);
tcFallbackHistory=false(cfg.iterations,1);
tcReasonHistory=strings(cfg.iterations,1);
tcRawBestPathHistory=cell(cfg.iterations,1);
tcCandidatePathHistory=cell(cfg.iterations,1);
tcBestPathHistory=cell(cfg.iterations,1);
tcCachedRawPath=[];tcCachedCandidatePath=[];
tcCachedCandidateLength=NaN;tcCachedCandidateTurns=NaN;
tcBestPath=[];tcBestLength=inf;tcBestTurns=inf;
tcBestIteration=NaN;tcSourceRawIteration=NaN;
stagnationCount=0;
stagnationReference=max(3,round(0.1*cfg.iterations));

for iteration=1:cfg.iterations
    bestAtIterationStart=bestLength;
    rawBestPathChanged=false;
    temperatureNow=1+cfg.transitionTemperatureGain* ...
        min(stagnationCount/stagnationReference,1);
    temperatureHistory(iteration)=temperatureNow;
    stagnationHistory(iteration)=stagnationCount;
    entropySum=0;entropyCount=0;
    headroomDecisionCount=0;headroomActiveCount=0;
    headroomRetainedRatioSum=0;
    routes=cell(1,cfg.antCount);lengths=zeros(1,cfg.antCount);
    for ant=1:cfg.antCount
        current=S;path=S;pathLength=0;visited=false(1,N);visited(S)=true;
        stepIndex=0;
        while current~=E
            stepIndex=stepIndex+1;
            candidates=find(D(current,:)>0&~visited);
            if isempty(candidates),break;end
            weights=Tau(current,candidates).^cfg.alpha.*Eta(candidates).^cfg.beta;
            headroomActive=false;retainedCandidateRatio=1;
            if cfg.transitionHeadroomExponent>0&&isfinite(bestLength)
                rawHeadroom=bestLength-pathLength- ...
                    edgeLowerBound(current,candidates);
                positiveHeadroom=max(rawHeadroom,0);
                if any(positiveHeadroom>0)
                    if cfg.transitionHeadroomExponent==1
                        headroomFactor=positiveHeadroom;
                    elseif cfg.transitionHeadroomExponent==0.5
                        headroomFactor=sqrt(positiveHeadroom);
                    else
                        headroomFactor=positiveHeadroom.^ ...
                            cfg.transitionHeadroomExponent;
                    end
                    weightedByHeadroom=weights.*headroomFactor;
                    if all(isfinite(weightedByHeadroom))&& ...
                            sum(weightedByHeadroom)>0
                        weights=weightedByHeadroom;
                        headroomActive=true;
                        retainedCandidateRatio=nnz(positiveHeadroom>0)/ ...
                            numel(candidates);
                    end
                end
            end
            headroomDecisionCount=headroomDecisionCount+1;
            headroomActiveCount=headroomActiveCount+double(headroomActive);
            headroomRetainedRatioSum=headroomRetainedRatioSum+ ...
                retainedCandidateRatio;
            [probabilities,~,normalizedEntropy]= ...
                transition_temperature_probabilities(weights,stagnationCount, ...
                cfg.iterations,cfg.transitionTemperatureGain,true);
            entropySum=entropySum+normalizedEntropy;
            entropyCount=entropyCount+1;
            if cfg.indexedRandomMode
                randomDraw=indexedUniforms(iteration,ant,stepIndex);
            else
                randomDraw=rand;
            end
            selected=find(cumsum(probabilities)>=randomDraw,1,'first');
            if isempty(selected),selected=numel(candidates);end
            next=candidates(selected);
            pathLength=pathLength+D(current,next);
            current=next;path(end+1)=current;visited(current)=true; %#ok<AGROW>
        end
        routes{ant}=path;
        if current==E
            lengths(ant)=pathLength;
            if pathLength<bestLength-1e-12
                bestLength=pathLength;bestPath=path;bestIteration=iteration;
                bestTurnCount=countPathTurns(path,nCols);
                rawBestPathChanged=true;
            elseif abs(pathLength-bestLength)<=1e-12
                candidateTurnCount=countPathTurns(path,nCols);
                if candidateTurnCount<bestTurnCount
                    bestPath=path;bestTurnCount=candidateTurnCount;
                    rawBestPathChanged=true;
                end
            end
        end
    end
    if entropyCount>0
        transitionEntropyHistory(iteration)=entropySum/entropyCount;
    end
    if headroomDecisionCount>0
        headroomActivationHistory(iteration)= ...
            headroomActiveCount/headroomDecisionCount;
        headroomRetainedCandidateRatioHistory(iteration)= ...
            headroomRetainedRatioSum/headroomDecisionCount;
    end

    successful=lengths>0;
    if any(successful),iterationBest(iteration)=min(lengths(successful));end
    if iteration==1||isnan(bestSoFar(iteration-1))
        bestSoFar(iteration)=iterationBest(iteration);
    elseif isnan(iterationBest(iteration))
        bestSoFar(iteration)=bestSoFar(iteration-1);
    else
        bestSoFar(iteration)=min(bestSoFar(iteration-1),iterationBest(iteration));
    end

    if isempty(evaporationGuide)||cfg.qEvaporationSpread==0
        rhoNow=cfg.rho;
        rhoHistory(iteration)=rhoNow;
        rhoMinHistory(iteration)=rhoNow;
        rhoMaxHistory(iteration)=rhoNow;
    else
        fade=1-(iteration-1)/max(cfg.iterations-1,1);
        rhoNow=cfg.rho+cfg.qEvaporationSpread*fade.* ...
            (1-2*evaporationGuide);
        rhoNow=min(max(rhoNow,0.05),0.80);
        legalRho=rhoNow(D>0);
        rhoHistory(iteration)=mean(legalRho);
        rhoMinHistory(iteration)=min(legalRho);
        rhoMaxHistory(iteration)=max(legalRho);
    end

    DeltaTau=zeros(N,N);
    successfulAnts=find(successful);
    for ant=successfulAnts
        route=routes{ant};deposit=cfg.depositStrength/lengths(ant);
        for step=1:numel(route)-1
            x=route(step);y=route(step+1);
            DeltaTau(x,y)=DeltaTau(x,y)+deposit;
            DeltaTau(y,x)=DeltaTau(y,x)+deposit;
        end
    end
    Tau=(1-rhoNow).*Tau+DeltaTau;

    if bestLength<bestAtIterationStart-1e-12
        stagnationCount=0;
    else
        stagnationCount=stagnationCount+1;
    end

    % Observer-only secondary optimization.  The TC-LVDP result is kept in
    % an independent delivered-path archive and never changes the ACO search
    % incumbent, pheromone, Q values, stagnation state, or transition rule.
    if tcEnabled&&~isempty(bestPath)
        tcRawBestPathHistory{iteration}=bestPath;
        if rawBestPathChanged||isempty(tcCachedCandidatePath)
            tcTimer=tic;
            rawPathRC=nodesToRC(bestPath,nCols);
            tcOptions=struct('enabled',true, ...
                'allowCornerCutting',~cfg.noCornerCutting);
            tcResult=refine_path_global_visibility(rawPathRC,gridMap,tcOptions);
            tcElapsedSecondsHistory(iteration)=toc(tcTimer);
            tcExecutedHistory(iteration)=true;
            tcFallbackHistory(iteration)=tcResult.fallbackUsed;
            tcReasonHistory(iteration)=string(tcResult.reason);
            assert(abs(tcResult.rawLength-bestLength)<= ...
                1e-10*max(1,bestLength), ...
                'TC-LVDP and ACO use inconsistent raw path lengths.');
            tcCachedRawPath=bestPath;
            tcCachedCandidatePath=rcPathToNodes(tcResult.pathRC,nCols);
            tcCachedCandidateLength=tcResult.length;
            tcCachedCandidateTurns=tcResult.turnCount;
        else
            assert(isequal(bestPath,tcCachedRawPath), ...
                'The cached TC-LVDP candidate does not match the raw incumbent.');
            tcReasonHistory(iteration)="cached_unchanged_raw_incumbent";
        end
        tcCandidatePathHistory{iteration}=tcCachedCandidatePath;
        tcCandidateLengthHistory(iteration)=tcCachedCandidateLength;
        tcCandidateTurnHistory(iteration)=tcCachedCandidateTurns;
        if tcCachedCandidateLength<tcBestLength-1e-12|| ...
                (abs(tcCachedCandidateLength-tcBestLength)<=1e-12&& ...
                tcCachedCandidateTurns<tcBestTurns)
            lengthImproved=tcCachedCandidateLength<tcBestLength-1e-12;
            tcBestLength=tcCachedCandidateLength;
            tcBestTurns=tcCachedCandidateTurns;
            tcBestPath=tcCachedCandidatePath;
            tcSourceRawIteration=iteration;
            if lengthImproved||isnan(tcBestIteration)
                tcBestIteration=iteration;
            end
        end
        tcBestSoFar(iteration)=tcBestLength;
        tcBestTurnHistory(iteration)=tcBestTurns;
        tcBestPathHistory{iteration}=tcBestPath;
    end
end

if isempty(bestPath),turnCount=NaN;else,turnCount=bestTurnCount;end
if ~tcEnabled
    tcBestLength=NaN;tcBestTurns=NaN;tcBestIteration=NaN;
    tcSourceRawIteration=NaN;tcBestPath=[];
end
tcLvdp=struct('mode',cfg.secondaryOptimizationMode, ...
    'enabled',tcEnabled, ...
    'candidateLengthHistory',tcCandidateLengthHistory, ...
    'bestSoFar',tcBestSoFar, ...
    'candidateTurnHistory',tcCandidateTurnHistory, ...
    'bestTurnHistory',tcBestTurnHistory, ...
    'elapsedSecondsHistory',tcElapsedSecondsHistory, ...
    'totalSeconds',sum(tcElapsedSecondsHistory), ...
    'executedHistory',tcExecutedHistory, ...
    'fallbackHistory',tcFallbackHistory, ...
    'reasonHistory',tcReasonHistory, ...
    'rawBestPathHistory',{tcRawBestPathHistory}, ...
    'candidatePathHistory',{tcCandidatePathHistory}, ...
    'bestPathHistory',{tcBestPathHistory}, ...
    'bestPath',tcBestPath,'bestLength',tcBestLength, ...
    'bestIteration',tcBestIteration,'turnCount',tcBestTurns, ...
    'sourceRawIteration',tcSourceRawIteration);
result=struct('success',~isempty(bestPath),'bestPath',bestPath, ...
    'turnCount',turnCount, ...
    'bestLength',bestLength,'bestIteration',bestIteration, ...
    'iterationBest',iterationBest,'bestSoFar',bestSoFar, ...
    'temperatureHistory',temperatureHistory, ...
    'stagnationHistory',stagnationHistory, ...
    'transitionEntropyHistory',transitionEntropyHistory, ...
    'headroomActivationHistory',headroomActivationHistory, ...
    'headroomRetainedCandidateRatioHistory', ...
    headroomRetainedCandidateRatioHistory, ...
    'rhoHistory',rhoHistory,'rhoMinHistory',rhoMinHistory, ...
    'rhoMaxHistory',rhoMaxHistory,'finalPheromone',Tau, ...
    'tcLvdp',tcLvdp);
end

%% Q-learning 与 Q->信息素
function distance=octileGoalDistance(nodeCount,columnCount,goalRC)
nodes=0:nodeCount-1;
rows=floor(nodes/columnCount)+1;
columns=mod(nodes,columnCount)+1;
deltaRow=abs(rows-goalRC(1));deltaColumn=abs(columns-goalRC(2));
distance=max(deltaRow,deltaColumn)+(sqrt(2)-1).*min(deltaRow,deltaColumn);
end

function turnCount=countPathTurns(path,columnCount)
if numel(path)<3,turnCount=0;return;end
[rows,columns]=nodeToRC(path,columnCount);
directions=diff([rows(:) columns(:)],1,1);
turnCount=sum(any(diff(directions,1,1)~=0,2));
end

function [Q,returns]=trainQ(D,S,E,mapSize,cfg,seed)
N=size(D,1);nCols=mapSize(2);
Q=zeros(N,N);returns=zeros(cfg.qEpisodes,1);
neighbors=cell(N,1);
for node=1:N,neighbors{node}=find(D(node,:)>0);end
free=find(~cellfun(@isempty,neighbors))';free(free==E)=[];
[goalR,goalC]=nodeToRC(E,nCols);
distance=zeros(1,N);
for node=1:N
    [r,c]=nodeToRC(node,nCols);distance(node)=hypot(r-goalR,c-goalC);
end
maxSteps=min(600,max(200,round(0.5*N)));
rng(seed,'twister');

for episode=1:cfg.qEpisodes
    if mod(episode,4)==0,state=S;else,state=free(randi(numel(free)));end
    epsilon=cfg.qEpsilonEnd+(cfg.qEpsilonStart-cfg.qEpsilonEnd)* ...
        (1-episode/cfg.qEpisodes)^2;
    for step=1:maxSteps
        actions=neighbors{state};if isempty(actions),break;end
        if rand<epsilon
            action=actions(randi(numel(actions)));
        else
            values=Q(state,actions);tied=actions(values==max(values));
            action=tied(randi(numel(tied)));
        end
        next=action;
        reward=cfg.progressReward*(distance(state)-distance(next))-D(state,next);
        terminal=(next==E);
        if terminal
            reward=reward+cfg.goalReward;target=reward;
        else
            target=reward+cfg.qDiscount*max(Q(next,neighbors{next}));
        end
        Q(state,action)=Q(state,action)+cfg.qLearningRate*(target-Q(state,action));
        returns(episode)=returns(episode)+reward;
        state=next;if terminal,break;end
    end
end
end

function [Tau,evaporationGuide]=qToPheromone(Q,D,tauMin,tauMax,contrast,mode,confidenceCap,confidenceGate)
%QTOPHEROMONE Convert Q values to initial pheromone.
% fixed:      the original global Q normalization used by Q-ACO.
% confidence: each state uses Q-action separation as its confidence.
if nargin<6,mode='fixed';end
if nargin<7,confidenceCap=0.75;end
if nargin<8,confidenceGate=0;end
legal=D>0;
Tau=tauMin*ones(size(Q));
evaporationGuide=0.5*ones(size(Q));

switch lower(mode)
    case 'fixed'
        values=Q(legal);low=min(values);high=max(values);
        if high<=low
            score=0.5*ones(size(Q));
        else
            score=(Q-low)/(high-low);
        end
        score=min(max(score,0),1).^contrast;
        Tau(legal)=tauMin+(tauMax-tauMin)*score(legal);
        evaporationGuide(legal)=score(legal);

    case 'confidence'
        % A Q value is trusted only when its best action is clearly better
        % than the second-best legal action. Ambiguous states keep a nearly
        % uniform prior, preserving ACO exploration.
        nState=size(Q,1);
        for state=1:nState
            actions=find(legal(state,:));
            if isempty(actions),continue;end
            values=Q(state,actions);
            qLow=min(values);qHigh=max(values);qRange=qHigh-qLow;
            if qRange<=eps
                localScore=0.5*ones(size(values));
                confidence=0;
            else
                localScore=((values-qLow)/qRange).^contrast;
                if isscalar(values)
                    confidence=1;
                else
                    sortedValues=sort(values,'descend');
                    confidence=(sortedValues(1)-sortedValues(2))/(qRange+eps);
                end
            end
            % Cap the prior at 0.75: even a confident Q estimate leaves
            % some room for ACO to correct a misleading early preference.
            confidence=min(max(confidence,0),confidenceCap);
            % Keep Q-learning initial pheromone exactly as before.
            priorScore=0.5+confidence*(localScore-0.5);
            Tau(state,actions)=tauMin+(tauMax-tauMin)*priorScore;

            % Only the pheromone evaporation guide is confidence-gated.
            gatedScore=apply_q_confidence_gate(localScore,confidence,confidenceGate);
            evaporationGuide(state,actions)=gatedScore;
        end

    otherwise
        error('Unknown Q pheromone initialization mode: %s',mode);
end
end

%% 地图生成
function maps=generateMapSuite(mapCount,cfg)
maps=repmat(struct('Name','','Grid',[],'Start',[],'Goal',[], ...
    'Density',[],'Seed',[]),mapCount,1);
settingCount=size(cfg.mapSizes,1);
for k=1:mapCount
    setting=mod(k-1,settingCount)+1;
    cycle=floor((k-1)/settingCount)+1;
    sz=cfg.mapSizes(setting,:);density=cfg.mapDensities(setting);
    seed=cfg.masterSeed+10000*cycle+100*setting;
    G=randomConnected(sz,density,seed,cfg.noCornerCutting);
    maps(k)=struct('Name',sprintf('Map%02d random %dx%d d%.0f', ...
        k,sz(1),sz(2),100*density),'Grid',G,'Start',[1 1], ...
        'Goal',sz,'Density',nnz(G)/numel(G),'Seed',seed);
end
end

function G=randomConnected(sz,density,seed,noCornerCutting)
for attempt=1:2000
    rng(seed+attempt-1,'twister');
    protected=false(sz);protected(1,1)=true;protected(end,end)=true;
    protected(1,2)=true;protected(2,1)=true;
    protected(end,end-1)=true;protected(end-1,end)=true;
    candidates=find(~protected);count=min(numel(candidates),round(density*prod(sz)));
    chosen=candidates(randperm(numel(candidates),count));
    G=false(sz);G(chosen)=true;
    D=gridAdjacency(G,noCornerCutting);
    if ~isempty(breadthFirstPath(D,1,prod(sz))),return;end
end
error('无法生成连通的 %dx%d 随机地图。',sz(1),sz(2));
end

function D=gridAdjacency(G,noCornerCutting)
[rows,cols]=size(G);N=rows*cols;D=zeros(N,N);
directions=[-1 -1;-1 0;-1 1;0 -1;0 1;1 -1;1 0;1 1];
for row=1:rows
    for col=1:cols
        if G(row,col),continue;end
        from=rcToNode([row col],cols);
        for k=1:8
            dr=directions(k,1);dc=directions(k,2);nr=row+dr;nc=col+dc;
            if nr<1||nr>rows||nc<1||nc>cols||G(nr,nc),continue;end
            if noCornerCutting&&dr~=0&&dc~=0&&(G(row,nc)||G(nr,col)),continue;end
            to=rcToNode([nr nc],cols);D(from,to)=hypot(dr,dc);
        end
    end
end
end

function path=breadthFirstPath(D,S,E)
N=size(D,1);queue=zeros(N,1);queue(1)=S;head=1;tail=1;
seen=false(N,1);seen(S)=true;parent=zeros(N,1);
while head<=tail
    u=queue(head);head=head+1;if u==E,break;end
    for v=find(D(u,:)>0)
        if ~seen(v),seen(v)=true;parent(v)=u;tail=tail+1;queue(tail)=v;end
    end
end
if ~seen(E),path=[];return;end
path=E;u=E;
while u~=S,u=parent(u);path(end+1)=u;end %#ok<AGROW>
path=fliplr(path);
end

%% 绘图
function plotMapPages(details,cfg)
n=numel(details);perPage=cfg.mapsPerFigure;pageCount=ceil(n/perPage);
for page=1:pageCount
    first=(page-1)*perPage+1;last=min(page*perPage,n);indices=first:last;
    columns=numel(indices);
    fig=figure('Color','w','Position',[30 40 440*columns 850]);
    for j=1:columns
        idx=indices(j);d=details(idx);item=d.Map;
        subplot(2,columns,j);
        imagesc(1-item.Grid);colormap(gca,gray);axis equal tight;axis ij;hold on;
        h1=plotNodePath(d.Traditional.shortestPath,size(item.Grid,2),[0 0.447 0.741],1.4);
        h2=plotNodePath(d.QACO.shortestPath,size(item.Grid,2),[0.494 0.184 0.556],1.8);
        h3=plot(1,1,'go','MarkerFaceColor','g','MarkerSize',7);
        h4=plot(size(item.Grid,2),size(item.Grid,1),'rp','MarkerFaceColor','r','MarkerSize',10);
        title(sprintf('%s | obstacles %.1f%%',item.Name,100*item.Density), ...
            'Interpreter','none');xlabel('column');ylabel('row');
        if j==1,legend([h1 h2 h3 h4],{'Original ACO shortest',cfg.qAlgorithmName, ...
                'Start','Goal'},'Location','best');end

        subplot(2,columns,j+columns);hold on;grid on;
        plot(d.Traditional.meanConvergence,'Color',[0 0.447 0.741],'LineWidth',1.6);
        plot(d.QACO.meanConvergence,'Color',[0.494 0.184 0.556],'LineWidth',1.8);
        xlabel('iteration');ylabel('mean best-so-far length');
        title(sprintf('avg convergence: %.1f vs %.1f', ...
            mean(d.Traditional.bestIterations,'omitnan'), ...
            mean(d.QACO.bestIterations,'omitnan')));
        if j==1,legend('Original ACO',cfg.qAlgorithmName,'Location','best');end
    end
    try
    sgtitle(['Original uniform-pheromone ACO vs ' cfg.qAlgorithmName]);
    catch
    end
    fileName=sprintf('%s_maps_%02d_%02d.png',cfg.outputBase,first,last);
    try
        exportgraphics(fig,fileName,'Resolution',180);
    catch
        saveas(fig,fileName);
    end
end
end

function plotSummary(summary,cfg)
fig=figure('Color','w','Position',[80 80 1500 620]);
subplot(1,2,1);
bar([summary.TraditionalShortestLength summary.QACOShortestLength]);grid on;
set(gca,'XTick',1:height(summary),'XTickLabel',summary.Map);xtickangle(35);
ylabel('shortest path length');title('Shortest path across repeated runs');
legend('Original ACO',cfg.qAlgorithmName,'Location','best');
subplot(1,2,2);
bar([summary.TraditionalMeanConvergenceIteration ...
    summary.QACOMeanConvergenceIteration]);grid on;
set(gca,'XTick',1:height(summary),'XTickLabel',summary.Map);xtickangle(35);
ylabel('mean convergence iteration');title('Average first-best iteration (lower is better)');
legend('Original ACO',cfg.qAlgorithmName,'Location','best');
try
    exportgraphics(fig,[cfg.outputBase '_summary.png'],'Resolution',180);
catch
    saveas(fig,[cfg.outputBase '_summary.png']);
end
end

function handle=plotNodePath(path,nCols,color,width)
if isempty(path),handle=plot(nan,nan,'-','Color',color);return;end
r=floor((path-1)/nCols)+1;c=mod(path-1,nCols)+1;
handle=plot(c,r,'-','Color',color,'LineWidth',width);
end

%% 小工具
function value=percentDecrease(reference,newValue)
if ~isfinite(reference)||~isfinite(newValue)||reference==0,value=NaN; ...
else,value=100*(reference-newValue)/reference;end
end

function text=numberOrFail(value)
if isfinite(value),text=sprintf('%.3f',value);else,text='FAIL';end
end

function text=integerOrFail(value)
if isfinite(value),text=sprintf('%d',round(value));else,text='--';end
end

function node=rcToNode(rc,nCols),node=(rc(1)-1)*nCols+rc(2);end
function [r,c]=nodeToRC(node,nCols),r=floor((node-1)/nCols)+1;c=mod(node-1,nCols)+1;end

function pathRC=nodesToRC(path,nCols)
path=path(:);
pathRC=[floor((path-1)/nCols)+1 mod(path-1,nCols)+1];
end

function path=rcPathToNodes(pathRC,nCols)
path=reshape((pathRC(:,1)-1)*nCols+pathRC(:,2),1,[]);
end
