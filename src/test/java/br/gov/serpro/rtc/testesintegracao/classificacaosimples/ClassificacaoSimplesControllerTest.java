package br.gov.serpro.rtc.testesintegracao.classificacaosimples;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import org.hamcrest.Matchers;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;

/**
 * Testes de integração do endpoint auxiliar de listagem de cClassTrib vigentes,
 * usado pela tela da calculadora.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("testes")
class ClassificacaoSimplesControllerTest {

    private static final String ENDPOINT = "/calculadora/simples-nacional/classificacoes";

    @Autowired
    private MockMvc mockMvc;

    @Test
    void deveListarClassificacoesVigentesSemDuplicarCodigos() throws Exception {
        mockMvc.perform(get(ENDPOINT).param("data", "2027-01-01"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.length()", Matchers.greaterThan(0)))
                .andExpect(jsonPath("$[?(@.codigo == '000001')]", Matchers.hasSize(1)))
                .andExpect(jsonPath("$[?(@.codigo == '000001')].tpRBSN", Matchers.contains(1)))
                .andExpect(jsonPath("$[?(@.codigo == '000001')].tpRBSNDescricao",
                        Matchers.contains("Receita bruta - interna")))
                .andExpect(jsonPath("$[?(@.codigo == '000001')].descricao",
                        Matchers.contains(Matchers.startsWith("Situações tributadas integralmente"))));
    }

    @Test
    void deveFiltrarPorDocumentoFiscalQuandoInformado() throws Exception {
        String todos = mockMvc.perform(get(ENDPOINT).param("data", "2027-01-01"))
                .andReturn().getResponse().getContentAsString();
        int total = com.jayway.jsonpath.JsonPath.<Integer>read(todos, "$.length()");

        mockMvc.perform(get(ENDPOINT).param("data", "2027-01-01").param("tpDoc", "65"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.length()", Matchers.allOf(Matchers.greaterThan(0), Matchers.lessThan(total))));
    }

    @Test
    void deveRejeitarRequisicaoSemData() throws Exception {
        mockMvc.perform(get(ENDPOINT))
                .andExpect(status().isBadRequest());
    }

    @Test
    void deveRejeitarDataMalFormada() throws Exception {
        mockMvc.perform(get(ENDPOINT).param("data", "15/03/2027"))
                .andExpect(status().isBadRequest());
    }
}
