function export_model_images()

here = fileparts(mfilename('fullpath'));
mdl = 'smart_house_sim';
if ~bdIsLoaded(mdl), load_system(fullfile(here, [mdl '.slx'])); end
out = fullfile(here, 'figures');
if ~isfolder(out), mkdir(out); end

print(['-s' mdl], '-dpng', '-r150', fullfile(out, 'model_0.png'));
subs = find_system(mdl, 'SearchDepth', 1, 'BlockType', 'SubSystem');
for k = 1:numel(subs)
    print(['-s' subs{k}], '-dpng', '-r150', fullfile(out, sprintf('model_%d.png', k)));
    fprintf('model_%d.png  %s\n', k, get_param(subs{k}, 'Name'));
end
fprintf('Model images saved in %s\n', out);
end
