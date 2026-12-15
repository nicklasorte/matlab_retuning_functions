function tag = retune_states_tag_rev1(states, record_states)
%retune_states_tag_rev1  Short tag for a state list, for output file names.
%
%   tag = retune_states_tag_rev1(states) returns "lower48" when states is
%   the 48 contiguous states and DC (any order), and the codes joined
%   otherwise ("CANV").
%
%   tag = retune_states_tag_rev1(states, record_states) also returns "all"
%   when states is every state in record_states.
%
%   Built-ins: unique (sorted) with isequal, strjoin. Long joined names (about 100
%   characters for 49 states) pushed server paths toward the Windows
%   260-character limit.

arguments
    states (1, :) string
    record_states (1, :) string = strings(1, 0)
end

if ~isempty(record_states) && isequal(unique(states), unique(record_states))
    tag = "all";
elseif isequal(unique(states), unique(retune_lower48_rev1()))
    tag = "lower48";
else
    tag = strjoin(states, "");
end
end
