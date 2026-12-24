function format_workbook_rev1(app, file, widths, decimals, opts)
%format_workbook_rev1  Header style, filter, frozen header, column widths and number formats of a written workbook.
%
%   format_workbook_rev1(app, file, widths, decimals) formats every sheet
%   of a workbook that writetable wrote (header in row 1), in sheet order.
%   Values don't change.
%     widths    cell, one per sheet: width of each column, characters
%     decimals  cell, one per sheet: decimals shown in each column (NaN:
%               as stored)
%   Option page_header: text centered at the top of every printed page.
%
%   Errors: retune:workbook (a sheet or column count that doesn't match,
%   or a file writetable didn't write).
%
%   Built-ins considered: writetable has no cell formats, and its
%   PreserveFormat option needs a template with every row formatted;
%   Excel through actxserver is Windows only. So this edits the sheet XML
%   inside the file: unzip, fileread, regexprep, zip.
arguments
    app %#ok<INUSA> headless-first signature
    file (1, 1) string {mustBeFile}
    widths cell
    decimals cell
    opts.page_header (1, 1) string = ""
end
if strlength(opts.page_header) + count(opts.page_header, "&") > 250      % each & is written twice
    error("retune:workbook", "The page header is longer than the 250 characters Excel has room for (each & counts twice).");
end
d = string(tempname);
mkdir(d);
c = onCleanup(@() rmdir(d, "s"));
unzip(file, fullfile(d, "x"));
root = fullfile(d, "x");
wb = fileread(fullfile(root, "xl", "workbook.xml"));
rl = fileread(fullfile(root, "xl", "_rels", "workbook.xml.rels"));
rid = string(regexp(wb, '<sheet (?:[^">]|"[^"]*")*?r:id="([^"]+)"', "tokens"));
if numel(rid) ~= numel(widths) || numel(rid) ~= numel(decimals)
    error("retune:workbook", "%s has %d sheets; widths has %d and decimals %d.", file, numel(rid), numel(widths), numel(decimals));
end

% Styles: 0 plain (writetable's), then the header, then one per decimals value.
all_dec = cellfun(@(v) v(:)', decimals, UniformOutput=false);
dec = unique([all_dec{:}]);
dec = dec(~isnan(dec));
sf = fullfile(root, "xl", "styles.xml");
st = string(fileread(sf));
n_xf = str2double(extractBetween(st, '<cellXfs count="', '"'));
fmt = "";
xf = "<xf numFmtId=""0"" fontId=""1"" fillId=""2"" borderId=""0"" xfId=""0"" applyFont=""1"" applyFill=""1"" applyAlignment=""1""><alignment vertical=""center"" wrapText=""1""/></xf>";
for k = 1:numel(dec)
    code = "0";
    if dec(k) > 0, code = "0." + join(repmat("0", 1, dec(k)), ""); end
    fmt = fmt + "<numFmt numFmtId=""" + (199 + k) + """ formatCode=""" + code + """/>";
    xf = xf + "<xf numFmtId=""" + (199 + k) + """ fontId=""0"" fillId=""0"" borderId=""0"" xfId=""0"" applyNumberFormat=""1""/>";
end
st = put(st, '<fonts count="1">', "<numFmts count=""" + numel(dec) + """>" + fmt + "</numFmts><fonts count=""2"">", numel(dec) > 0, '<fonts count="2">');
st = put(st, '</fonts>', "<font><b/><sz val=""11""/><color rgb=""FFFFFFFF""/><name val=""Calibri""/></font></fonts>");
st = put(st, '<fills count="2">', '<fills count="3">');
st = put(st, '</fills>', "<fill><patternFill patternType=""solid""><fgColor rgb=""FF1F3864""/><bgColor indexed=""64""/></patternFill></fill></fills>");
st = put(st, "<cellXfs count=""" + n_xf + """>", "<cellXfs count=""" + (n_xf + 1 + numel(dec)) + """>");
st = put(st, '</cellXfs>', xf + "</cellXfs>");
write_text(sf, st);

for s = 1:numel(rid)       % one file per sheet
    t = regexp(rl, ['<Relationship [^>]*Id="' char(rid(s)) '"[^>]*>'], "match", "once");
    p = fullfile(root, "xl", string(regexp(t, 'Target="([^"]+)"', "tokens", "once")));
    x = fileread(p);
    ref = regexp(x, '<dimension ref="A1:([A-Z]+)(\d+)"', "tokens", "once");
    if isempty(ref) || col_number(ref{1}) ~= numel(widths{s}) || numel(decimals{s}) ~= numel(widths{s})
        error("retune:workbook", "Sheet %d of %s doesn't have the %d columns its widths and decimals describe.", s, file, numel(widths{s}));
    end
    % Header row style, then the number columns, one pass per number format.
    e = strfind(x, '</row>');
    head = strrep(x(1:e(1)), 's="0"', "s=""" + n_xf + """");
    body = x(e(1) + 1:end);
    for k = 1:numel(dec)
        L = strjoin(col_letter(find(decimals{s} == dec(k))), "|");
        if L ~= ""
            body = regexprep(body, "(<c r=""(?:" + L + ")\d+"" s="")0""", "$1" + (n_xf + k) + """");
        end
    end
    x = string(head) + body;
    x = put(x, '<sheetView workbookViewId="0"/>', "<sheetView workbookViewId=""0""><pane ySplit=""1"" topLeftCell=""A2"" activePane=""bottomLeft"" state=""frozen""/></sheetView>");
    w = compose("<col min=""%d"" max=""%d"" width=""%g"" customWidth=""1""/>", [1:numel(widths{s}); 1:numel(widths{s}); widths{s}(:)']');
    x = regexprep(x, "<cols>.*?</cols>", "", "once");        % writetable's own widths; Excel takes one block
    x = put(x, '<sheetData>', "<cols>" + join(w, "") + "</cols><sheetData>");
    x = put(x, '<row r="1">', '<row r="1" ht="62" customHeight="1">');
    tail = "</sheetData><autoFilter ref=""A1:" + ref{1} + ref{2} + """/><pageMargins left=""0.5"" right=""0.5"" top=""0.75"" bottom=""0.75"" header=""0.3"" footer=""0.3""/><pageSetup orientation=""landscape""/>";
    if opts.page_header ~= ""
        h = replace(opts.page_header, ["&", "<", ">"], ["&amp;&amp;", "&lt;", "&gt;"]);
        tail = tail + "<headerFooter><oddHeader>&amp;C" + h + "</oddHeader></headerFooter>";
    end
    write_text(p, put(x, '</sheetData>', tail));
end
z = fullfile(d, "out.zip");
top = string({dir(root).name});
zip(z, cellstr(top(~ismember(top, [".", ".."]))), root);      % folders are zipped whole
movefile(z, file, "f");
end

function x = put(x, a, b, tf, b2)
% Replace a with b (b2 when tf is false); a must be there exactly once.
if nargin > 3 && ~tf, b = b2; end
if count(x, a) ~= 1
    error("retune:workbook", "Unexpected workbook XML: %d of ""%s"".", count(x, a), a);
end
x = replace(x, a, b);
end

function write_text(f, x)
fid = fopen(f, "w", "n", "UTF-8");
c = onCleanup(@() fclose(fid));
fwrite(fid, char(x), "char");
end

function L = col_letter(n)
% 1 is A, 27 is AA (two letters are enough: 702 columns).
L = strings(1, numel(n));
for k = 1:numel(n)
    a = floor((n(k) - 1) / 26);
    b = mod(n(k) - 1, 26);
    L(k) = string(char(65 + b));
    if a > 0, L(k) = string(char(64 + a)) + L(k); end
end
end

function n = col_number(L)
n = 0;
for ch = char(L), n = 26 * n + ch - 64; end
end
