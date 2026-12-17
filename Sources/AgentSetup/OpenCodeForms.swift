/// Keep provider field keys and option values inside OpenCode. The editor only needs visible questions.
extension OpenCodePlugin {
    static var forms: String {
        #"""
        async function pendingForm(api, sessionID, formID) {
          const pending = await api.list({sessionID});
          const entries = Array.isArray(pending) ? pending : pending?.items ?? pending?.forms;
          if (!Array.isArray(entries) || entries.length > 256 ||
              entries.filter(f => f.id === formID && f.sessionID === sessionID).length !== 1) return;
          const form = await api.get({sessionID, formID});
          if (form?.sessionID !== sessionID || form.id !== formID ||
              [form.state?.status, form.state?.type].some(value => value != null && value !== "pending") ||
              !Array.isArray(form.fields) || !form.fields.length || form.fields.length > 4) return;
          if (typeof form.title !== "string" || Buffer.byteLength(form.title) > 128) return;
          const keys = new Set();
          const questions = [];
          const bindings = [];
          const fits = (value, limit) => text(value)?.trim() && Buffer.byteLength(value) <= limit;
          for (const field of form.fields) {
            const {key, type, title, description, options = []} = field;
            if (!fits(key, 256) || keys.has(key) || field.hidden || field.when?.length ||
                !["string","multiselect"].includes(type) || field.default != null ||
                field.pattern != null || field.format != null || field.minLength != null || field.maxLength != null ||
                field.minItems > 1 || field.maxItems != null && field.maxItems < options.length ||
                !Array.isArray(options) || options.length > 4 || options.length === 1 ||
                type === "multiselect" && !options.length) return;
            keys.add(key);
            if (title && !fits(title, 2000) || description && !fits(description, 2000)) return;
            const question = [text(title) ?? key, text(description)].filter(Boolean).join("\n");
            if (!fits(question, 2000) || !options.every(o => fits(o.label, 128) && fits(o.value, 2000) &&
                (!o.description || fits(o.description, 1024))) ||
                new Set(options.map(o => o.label)).size !== options.length ||
                new Set(options.map(o => o.value)).size !== options.length) return;
            const multiSelect = type === "multiselect";
            const allowCustom = !options.length || field.custom === true;
            questions.push({question, header:text(form.title) ?? "", multiSelect, allowCustom,
              options:options.map(o => ({label:o.label,description:o.description ?? ""}))});
            bindings.push({key, multiSelect, allowCustom, choices:options.map(o => [o.label,o.value])});
          }
          const input = JSON.stringify({sessionID,id:formID,questions});
          if (Buffer.byteLength(input) > 16384) return;
          return {input, bindings};
        }

        function formAnswer(bindings, output) {
          const values = JSON.parse(output);
          if (!Array.isArray(values) || values.length !== bindings.length) return;
          const pairs = [];
          for (const [index, field] of bindings.entries()) {
            const item = values[index];
            let selected;
            if (Array.isArray(item?.labels) && !("text" in item)) {
              if (!item.labels.length || item.labels.length > field.choices.length ||
                  new Set(item.labels).size !== item.labels.length) return;
              const choices = new Map(field.choices);
              if (!item.labels.every(label => choices.has(label))) return;
              selected = item.labels.map(label => choices.get(label));
            } else if (field.allowCustom && text(item?.text)?.trim() && !("labels" in item) &&
                       Buffer.byteLength(item.text) <= 2000) {
              selected = [item.text];
            } else return;
            if (!field.multiSelect && selected.length !== 1) return;
            pairs.push([field.key,field.multiSelect ? selected : selected[0]]);
          }
          return Object.fromEntries(pairs);
        }

        """#
    }
}
