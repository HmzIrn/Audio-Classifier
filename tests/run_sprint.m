function run_sprint(n)
    r = runtests(sprintf('tests/sprint%d', n));
    disp(table(r)); assert(all([r.Passed]), 'Sprint %d has failing tests', n);
end
