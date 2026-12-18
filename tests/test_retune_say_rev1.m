classdef test_retune_say_rev1 < matlab.unittest.TestCase
    %TEST_RETUNE_SAY_REV1 Time-stamped progress line: printed, and added to
    %   the app's log when it has one.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src", "pipeline")));
        end
    end

    methods (Test)
        function printsTimeThenTwoSpacesThenMessage(testCase)
            % "HH:mm:ss" + two spaces + the message, one line.
            txt = strtrim(string(evalc('retune_say_rev1([], "made-up message 1")')));
            testCase.verifyNotEmpty(regexp(txt, "^\d\d:\d\d:\d\d  made-up message 1$", "once"));
        end

        function appWithoutLogArea(testCase)
            % A struct app without log_area: printed only, no error.
            txt = string(evalc('retune_say_rev1(struct(other=1), "x")'));
            testCase.verifyTrue(endsWith(strtrim(txt), "  x"));
        end

        function appendsToTheAppLog(testCase)
            % An app with a log_area text area: the line is added under the
            % existing lines (2 lines after one call, 3 after two).
            fig = uifigure(Visible="off");
            testCase.addTeardown(@delete, fig);
            app = struct(log_area=uitextarea(fig, Value="first line"));
            evalc('retune_say_rev1(app, "second")');
            evalc('retune_say_rev1(app, "third")');
            v = string(app.log_area.Value);
            testCase.verifyEqual(numel(v), 3);
            testCase.verifyEqual(v(1), "first line");
            testCase.verifyNotEmpty(regexp(v(2), "^\d\d:\d\d:\d\d  second$", "once"));
            testCase.verifyTrue(endsWith(v(3), "  third"));
        end

        function messageMustBeOneString(testCase)
            testCase.verifyError(@() retune_say_rev1([], ["a", "b"]), "MATLAB:validation:IncompatibleSize");
        end
    end
end
