function s = retune_lower48_rev1()
%retune_lower48_rev1  The 48 contiguous states and DC, as two-letter codes.
%
%   s = retune_lower48_rev1() returns 49 codes: no Alaska, Hawaii, or
%   territories. Used for states = "lower48".

s = ["AL","AZ","AR","CA","CO","CT","DE","DC","FL","GA","ID","IL","IN","IA", ...
    "KS","KY","LA","ME","MD","MA","MI","MN","MS","MO","MT","NE","NV","NH","NJ","NM","NY", ...
    "NC","ND","OH","OK","OR","PA","RI","SC","SD","TN","TX","UT","VT","VA","WA","WV","WI","WY"];
end
